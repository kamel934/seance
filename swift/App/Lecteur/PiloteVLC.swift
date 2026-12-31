import AVFoundation
import SwiftUI
import UIKit
import VelvoCoeur
#if canImport(VLCKit)
import VLCKit

/// VLC : tous les formats que l’iPhone ne sait pas lire lui-même.
final class PiloteVLC: Pilote {
    private let signaler: (Signal) -> Void
    let dessin = DessinVLC()
    private var lecteur: VLCMediaPlayer?
    fileprivate var oreille: Oreille?
    /// Ceux que l’on vient de quitter, le temps qu’ils s’arrêtent.
    private var partants = DispatchGroup()
    private var bibliotheque: VLCLibrary?
    private var depart = 0.0
    private var voulue = 1.0
    private var coupe = false
    /// Comment l’image se pose à sa place.
    var format = Format.entiere { didSet { if format != oldValue { ajuster() } } }
    private var imposees = ""
    /// Une pause demandée avant même le départ tient toujours au moment de partir.
    private var veut = false
    /// La vidéo a démarré : position, vitesse et son ne se règlent qu’à partir de là.
    private var lance = false
    private var duree = 0.0
    /// Dernière position connue : VLC oublie la sienne en s’arrêtant.
    private var ici = 0.0
    /// Le dernier saut, et si VLC a fini de charger depuis.
    private var saut: Task<Void, Never>?
    private var recharge = false
    /// Hors de l’appli, VLC ne décode que le son.
    private var cachee = false
    var rouvrir: () -> Void = {}
    var ferme: () -> Void = {}

    init(_ s: @escaping (Signal) -> Void) {
        signaler = s
        dessin.pilote = self
    }

    // MARK: Ordres

    func charger(_ e: Essai, depart: Double) {
        lacher()
        guard let u = URL(string: e.adresse), let m = VLCMedia(url: u) else { return signaler(.erreur) }
        SessionSon.ouvrir()
        (self.depart, ici) = (depart, depart)
        m.addOption(":network-caching=\(e.hls || depart > 0 ? 3000 : 1500)")
        for (nom, valeur) in e.entetes {
            switch nom.lowercased() {
            case "user-agent": m.addOption(":http-user-agent=\(valeur)")
            case "referer": m.addOption(":http-referrer=\(valeur)")
            default: break
            }
        }
        let b = bibliotheque ?? VLCLibrary(options: ["--no-stats"])
        bibliotheque = b
        let l = VLCMediaPlayer(library: b), o = Oreille(self)
        (l.delegate, l.drawable, l.media, l.timeChangeUpdateInterval) = (o, dessin, m, 0.5)
        (lecteur, oreille, veut) = (l, o, true)
        ajuster()
        Task {
            await partir()
            if o === oreille, veut { lecteur?.play() }
        }
    }

    /// Une vidéo que l’on vient de quitter s’arrête encore.
    var part: Bool { partants.wait(timeout: .now()) == .timedOut }
    /// Attend qu’elle soit arrêtée et sa connexion fermée : beaucoup d’abonnements n’en ouvrent qu’une à la fois.
    func partir() async {
        let ceux = partants
        let partis: Bool = await withCheckedContinuation { suite in DispatchQueue.global(qos: .userInitiated).async { suite.resume(returning: ceux.wait(timeout: .now() + 4) == .success) } }
        if !partis, ceux === partants { partants = DispatchGroup() }
    }

    func lire() {
        veut = true
        SessionSon.ouvrir()
        lecteur?.play()
    }
    func pause() {
        veut = false
        lecteur?.pause()
    }
    func aller(_ s: Double) {
        let ms = Int(s * 1000)
        ici = s
        lecteur?.time = VLCTime(number: NSNumber(value: ms))
        suivreLeSaut(vers: Double(ms))
    }
    /// VLC annonce parfois la fin d’un saut avant son début, et croit ensuite qu’il dure toujours : son heure reste sur l’arrivée pendant que le film avance.
    private func suivreLeSaut(vers arrivee: Double) {
        recharge = false
        saut?.cancel()
        saut = Task { [weak self] in
            // Une seconde sur place alors que le film joue : l’heure est figée. Dix secondes sans que cela arrive : tout va bien.
            var fige = 0, reste = 40
            while fige < 4, reste > 0 {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self, let l = lecteur, let t = l.time.value?.doubleValue else { return }
                if !recharge || !l.isPlaying { continue }
                fige = abs(t - arrivee) <= 1 ? fige + 1 : 0
                reste -= 1
            }
            if fige == 4, let l = self?.lecteur, l.responds(to: NSSelectorFromString("setSeeking:")) { l.setValue(false, forKey: "seeking") }
        }
    }
    func muet(_ oui: Bool) {
        coupe = oui
        lecteur?.audio?.isMuted = oui
    }
    func vitesse(_ v: Double) {
        voulue = v
        if lance { lecteur?.rate = Float(v) }
    }
    /// VLC lit un fichier tel quel : il n’y a rien à choisir.
    func image(_: CGSize?) {}
    func audio(_ id: String) { choisir(id, lecteur?.audioTracks ?? [], .audio) }
    func sousTitre(_ id: String?) { if let id { choisir(id, lecteur?.textTracks ?? [], .text) } else { lecteur?.deselectAllTextTracks() } }
    private func choisir(_ id: String, _ l: [VLCMediaPlayer.Track], _ type: VLCMedia.TrackType) { if let i = l.firstIndex(where: { $0.trackId == id }) { lecteur?.selectTrack(at: i, type: type) } }

    func vider() {
        dessin.fermerPetite()
        lacher()
    }

    private func lacher() {
        guard lecteur != nil else { return }
        saut?.cancel()
        lecteur?.delegate = nil
        let partant = Partant(&lecteur)
        DispatchQueue.global(qos: .userInitiated).async(group: partants) { partant.arreter() }
        (oreille, lance, duree, depart, ici) = (nil, false, 0, 0, 0)
    }

    // MARK: Ce que dit VLC

    fileprivate func etat(_ s: VLCMediaPlayerState) {
        guard let l = lecteur else { return }
        switch s {
        case .playing:
            if !lance {
                lance = true
                if voulue != 1 { l.rate = Float(voulue) }
                if depart > 0 { aller(depart) }
                l.audio?.isMuted = coupe
                // Le son n’existe pas encore tout à fait : on le règle une seconde fois.
                Task { [weak l] in
                    try? await Task.sleep(for: .milliseconds(400))
                    if let l, l === lecteur { l.audio?.isMuted = coupe }
                }
                direPistes()
            }
            signaler(.joue(true))
            signaler(.pret)
        case .paused: signaler(.joue(false))
        case .opening: signaler(.attente)
        // Un arrêt avant la première image, ou loin de la fin, est une coupure.
        case .stopped: signaler(lance && (duree == 0 || ici >= duree - 20) ? .fin : .erreur)
        case .error: signaler(.erreur)
        default: break
        }
        dessin.rafraichir()
    }

    fileprivate func battre() {
        guard lance, let ms = lecteur?.time.value?.doubleValue else { return }
        ici = ms / 1000
        signaler(.temps(position: ici, charge: ici, duree: duree))
        dessin.placer()
        #if DEBUG
        tenirJournal()
        #endif
    }
    #if DEBUG
    /// Où VLC pose l’image, et ce qu’iOS y montre : de quoi savoir, dans un essai où elle a la mauvaise forme, lequel s’est trompé.
    private func tenirJournal() {
        guard let f = ProcessInfo.processInfo.environment["VELVO_JOURNAL"], let h = FileHandle(forWritingAtPath: f) else { return }
        for v in dessin.subviews.flatMap(\.subviews) {
            guard let c = v.layer as? AVSampleBufferDisplayLayer else { continue }
            let dedans = (c.sublayers ?? []).map { "\($0.frame)" }.joined(separator: " ")
            let ligne = "VLC \(Date.now.formatted(.iso8601.time(includingFractionalSeconds: true))) format=\(format.rawValue) imposees=\(imposees) place=\(dessin.bounds.size) image=\(v.frame) \(c.videoGravity.rawValue) dedans=\(dedans)\n"
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: Data(ligne.utf8))
        }
    }
    #endif
    /// De 0 à 1.
    fileprivate func charge(_ v: Float) {
        if v >= 1 { recharge = true }
        if lance { signaler(v < 1 ? .attente : .pret) }
    }
    fileprivate func longueur(_ ms: Int64) {
        duree = Double(ms) / 1000
        dessin.duree = ms
        dessin.rafraichir()
    }

    fileprivate func direPistes() {
        guard let l = lecteur else { return }
        // Une vidéo ouverte pendant que l’on est ailleurs : son image attendra.
        taire()
        func decrire(_ t: [VLCMediaPlayer.Track]) -> [Piste] { t.enumerated().map { i, p in Piste(id: p.trackId, nom: nomLangue(p.language ?? "", p.trackDescription ?? "", i + 1), langue: p.language ?? "", active: p.isSelected) } }
        signaler(.pistes(audio: decrire(l.audioTracks), sousTitres: decrire(l.textTracks)))
        if let v = l.videoTracks.first(where: \.isSelected)?.video, v.height > 0 { signaler(.images([], actuelle: CGSize(width: Double(v.width), height: Double(v.height)))) }
    }

    /// Les proportions que VLC doit donner à l’image ; vide : les siennes. Pour l’étirer, ce sont celles de sa place.
    private var proportions: String { format.proportions(dans: dessin.bounds.size).map { "\(Int($0.width)):\(Int($0.height))" } ?? "" }
    private func ajuster() {
        imposees = proportions
        // Étirée au point près, elle laisserait un filet noir : mieux vaut qu’elle déborde un rien.
        lecteur?.videoFitMode = format == .remplir || format == .etirer ? .larger : .smaller
        lecteur?.videoAspectRatio = imposees
    }
    /// L’écran a tourné : la place n’a plus la même forme.
    func revoirPlace() { if proportions != imposees { ajuster() } }

    var enPetit: Bool { dessin.enPetit }
    func rapetisser() { dessin.rapetisser() }
    func fermerPetite() { dessin.fermerPetite() }
    func cacher() {
        cachee = true
        taire()
    }
    private func taire() { if cachee, !enPetit, let l = lecteur, l.videoTracks.contains(where: \.isSelected) { l.deselectAllVideoTracks() } }
    func montrer() {
        guard cachee else { return }
        cachee = false
        if let l = lecteur, !l.videoTracks.isEmpty, !l.videoTracks.contains(where: \.isSelected) { l.selectTrack(at: 0, type: .video) }
    }
    /// Quand les commandes prennent le bas de l’écran, les sous-titres montent d’autant.
    func monterSousTitres(de h: CGFloat) { dessin.monterSousTitres(de: h) }

    fileprivate var joue: Bool { lecteur?.isPlaying == true }
    fileprivate var saute: Bool { lecteur?.isSeekable == true && duree > 0 }
    fileprivate var instant: Int64 { lecteur?.time.value?.int64Value ?? 0 }
}

/// Ce que dit un lecteur. VLC parle depuis ses propres fils : tout revient d’abord sur le fil principal.
/// Chaque lecteur a son oreille, pour qu’un mot en retard de celui que l’on quitte ne soit pas pris pour le suivant.
private final class Oreille: NSObject, VLCMediaPlayerDelegate {
    private weak var pilote: PiloteVLC?

    init(_ p: PiloteVLC) {
        pilote = p
        super.init()
    }
    private nonisolated func dire(_ faire: @escaping @MainActor (PiloteVLC) -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated { if let p = self.pilote, p.oreille === self { faire(p) } } }
    }
    nonisolated func mediaPlayerStateChanged(_ s: VLCMediaPlayerState) { dire { $0.etat(s) } }
    nonisolated func mediaPlayerBufferingChanged(_ v: Float) { dire { $0.charge(v) } }
    nonisolated func mediaPlayerTimeChanged(_: Notification) { dire { $0.battre() } }
    nonisolated func mediaPlayerLengthChanged(_ ms: Int64) { dire { $0.longueur(ms) } }
    nonisolated func mediaPlayerTrackAdded(_: String, with _: VLCMedia.TrackType) { dire { $0.direPistes() } }
    nonisolated func mediaPlayerTrackRemoved(_: String, with _: VLCMedia.TrackType) { dire { $0.direPistes() } }
    /// Une chaîne n’annonce la taille de son image qu’une fois la première décodée.
    nonisolated func mediaPlayerTrackUpdated(_: String, with _: VLCMedia.TrackType) { dire { $0.direPistes() } }
    nonisolated func mediaPlayerTrackSelected(_: VLCMedia.TrackType, selectedId _: String, unselectedId _: String) { dire { $0.direPistes() } }
}

/// Un lecteur que l’on quitte. VLC a parfois besoin du fil principal pour finir : le libérer depuis ce fil les ferait s’attendre l’un l’autre, et l’appli se figerait.
private nonisolated final class Partant: @unchecked Sendable {
    private var lecteur: VLCMediaPlayer?

    init(_ l: inout VLCMediaPlayer?) {
        lecteur = l
        l = nil
    }

    /// Rend la main une fois la vidéo arrêtée et sa connexion fermée.
    func arreter() {
        autoreleasepool {
            lecteur?.stop()
            let limite = Date().addingTimeInterval(3)
            while let s = lecteur?.state, s != .stopped, s != .error, Date() < limite { Thread.sleep(forTimeInterval: 0.02) }
        }
        autoreleasepool { lecteur = nil }
    }
}

/// La vue où VLC dessine, et sa petite fenêtre.
final class DessinVLC: UIView, @preconcurrency VLCPictureInPictureDrawable, @preconcurrency VLCPictureInPictureMediaControlling {
    weak var pilote: PiloteVLC?
    var duree: Int64 = 0
    private(set) var enPetit = false
    /// On a touché son bouton.
    private var demandee = false
    private var fenetre: (any VLCPictureInPictureWindowControlling)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        (backgroundColor, isUserInteractionEnabled, clipsToBounds, autoresizingMask) = (.black, false, true, [.flexibleWidth, .flexibleHeight])
    }
    @available(*, unavailable) required init?(coder _: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        for v in subviews { v.frame = bounds }
        pilote?.revoirPlace()
    }

    private var hauteur: CGFloat = 0
    func monterSousTitres(de h: CGFloat) {
        hauteur = h
        UIView.animate(withDuration: 0.25) { self.placer() }
    }
    /// VLC refait ses vues à chaque vidéo : l’image, et les sous-titres posés dessus.
    func placer() {
        for v in subviews.flatMap(\.subviews) {
            // La place qu’il donne à l’image a déjà la bonne forme : elle la remplit. De lui-même, iOS y garderait un moment les proportions d’avant.
            if let c = v.layer as? AVSampleBufferDisplayLayer, c.videoGravity != .resize { c.videoGravity = .resize }
            if String(describing: type(of: v)).contains("Subpicture") { v.transform = CGAffineTransform(translationX: 0, y: -hauteur) }
        }
    }

    func rapetisser() {
        if enPetit { return fermerPetite() }
        demandee = true
        fenetre?.startPictureInPicture()
    }
    func fermerPetite() { if enPetit { fenetre?.stopPictureInPicture() } }
    func rafraichir() { fenetre?.invalidatePlaybackState() }
    /// Seulement avec son bouton, jamais d’elle-même quand on quitte l’appli.
    @objc nonisolated func canStartPictureInPictureAutomaticallyFromInline() -> Bool { false }

    func mediaController() -> (any VLCPictureInPictureMediaControlling)? { self }
    func pictureInPictureReady() -> ((any VLCPictureInPictureWindowControlling)?) -> Void {
        { [weak self] f in
            self?.fenetre = f
            f?.stateChangeEventHandler = { [weak self] oui in
                guard let self else { return }
                enPetit = oui
                // Ouverte sans qu’on l’ait demandé : elle se referme aussitôt.
                if oui { if !demandee { fermerPetite() } } else {
                    demandee = false
                    pilote?.ferme()
                }
            }
        }
    }
    func play() { pilote?.lire() }
    func pause() { pilote?.pause() }
    func seek(by ms: Int64, completion fini: (() -> Void)!) {
        if let pilote { pilote.aller(Double(pilote.instant + ms) / 1000) }
        fini?()
    }
    func mediaLength() -> Int64 { duree }
    func mediaTime() -> Int64 { pilote?.instant ?? 0 }
    func isMediaSeekable() -> Bool { pilote?.saute == true }
    func isMediaPlaying() -> Bool { pilote?.joue == true }
}

struct VueVLC: UIViewRepresentable {
    let pilote: PiloteVLC
    var format: Format
    var arrondi: CGFloat = 0
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .black
        return v
    }
    func updateUIView(_ v: UIView, context: Context) {
        if pilote.dessin.superview !== v {
            pilote.dessin.frame = v.bounds
            v.addSubview(pilote.dessin)
        }
        pilote.format = format
        context.animate { v.arrondirAGauche(arrondi) }
    }
}
#else
/// Sans VLC, l’appli ne lit que ce que l’iPhone sait lire.
final class PiloteVLC: Pilote {
    private let signaler: (Signal) -> Void
    var rouvrir: () -> Void = {}
    var ferme: () -> Void = {}
    let enPetit = false, part = false
    init(_ s: @escaping (Signal) -> Void) { signaler = s }
    func partir() async {}
    func charger(_: Essai, depart _: Double) { DispatchQueue.main.async { self.signaler(.erreur) } }
    func lire() {}
    func pause() {}
    func aller(_: Double) {}
    func audio(_: String) {}
    func sousTitre(_: String?) {}
    func muet(_: Bool) {}
    func vitesse(_: Double) {}
    func image(_: CGSize?) {}
    func vider() {}
    func rapetisser() {}
    func fermerPetite() {}
    func cacher() {}
    func montrer() {}
    func monterSousTitres(de _: CGFloat) {}
}
struct VueVLC: View {
    let pilote: PiloteVLC
    var format: Format
    var arrondi: CGFloat = 0
    var body: some View { Color.black }
}
#endif
