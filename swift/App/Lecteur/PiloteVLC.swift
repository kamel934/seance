import SwiftUI
import UIKit
import VelvoCoeur
#if canImport(VLCKit)
import VLCKit

/// VLC : tous les formats que l’iPhone ne sait pas lire lui-même.
final class PiloteVLC: NSObject, Pilote {
    private let signaler: (Signal) -> Void
    let dessin = DessinVLC()
    private var lecteur: VLCMediaPlayer?
    private var bibliotheque: VLCLibrary?
    private var depart = 0.0
    private var voulue = 1.0
    private var coupe = false
    /// La vidéo a démarré : position, vitesse et son ne se règlent qu’à partir de là.
    private var lance = false
    private var duree = 0.0
    private var arretVoulu = false
    var rouvrir: () -> Void = {}
    var ferme: () -> Void = {}

    init(_ s: @escaping (Signal) -> Void) {
        signaler = s
        super.init()
        dessin.pilote = self
    }

    // MARK: Ordres

    func charger(_ e: Essai, depart: Double) {
        lacher()
        guard let u = URL(string: e.adresse), let m = VLCMedia(url: u) else { return signaler(.erreur) }
        SessionSon.ouvrir()
        self.depart = depart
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
        let l = VLCMediaPlayer(library: b)
        (l.delegate, l.drawable, l.media) = (self, dessin, m)
        lecteur = l
        l.play()
    }

    func lire() {
        SessionSon.ouvrir()
        lecteur?.play()
    }
    func pause() { lecteur?.pause() }
    func aller(_ s: Double) { lecteur?.time = VLCTime(number: NSNumber(value: Int(s * 1000))) }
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
        guard let l = lecteur else { return }
        l.delegate = nil
        l.stop()
        lecteur = nil
        (lance, duree, depart) = (false, 0, 0)
    }

    // MARK: Ce que dit VLC

    fileprivate func etat(_ s: VLCMediaPlayerState, _ l: VLCMediaPlayer) {
        guard l === lecteur else { return }
        switch s {
        case .playing:
            if !lance {
                lance = true
                if voulue != 1 { l.rate = Float(voulue) }
                if depart > 0 { aller(depart) }
                l.audio?.isMuted = coupe
                // Le son n’existe pas encore tout à fait : on le règle une seconde fois.
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    if l === lecteur { l.audio?.isMuted = coupe }
                }
                direPistes()
            }
            signaler(.joue(true))
            signaler(.pret)
        case .paused: signaler(.joue(false))
        case .opening: signaler(.attente)
        // Loin de la fin, un arrêt est une coupure.
        case .stopped: signaler(duree > 0 && position < duree - 20 ? .erreur : .fin)
        case .error: signaler(.erreur)
        default: break
        }
        dessin.rafraichir()
    }

    private var position: Double { Double(lecteur?.time.value?.int64Value ?? 0) / 1000 }

    fileprivate func battre(_ l: VLCMediaPlayer) {
        guard l === lecteur, lance else { return }
        signaler(.temps(position: position, charge: position, duree: duree))
    }
    fileprivate func charge(_ v: Float, _ l: VLCMediaPlayer) {
        guard l === lecteur, lance else { return }
        signaler(v < 100 ? .attente : .pret)
    }
    fileprivate func longueur(_ ms: Int64, _ l: VLCMediaPlayer) {
        guard l === lecteur else { return }
        duree = Double(ms) / 1000
        dessin.duree = ms
    }
    fileprivate func pistesChangees(_ l: VLCMediaPlayer) { if l === lecteur { direPistes() } }

    private func direPistes() {
        guard let l = lecteur else { return }
        func decrire(_ t: [VLCMediaPlayer.Track]) -> [Piste] { t.enumerated().map { i, p in Piste(id: p.trackId, nom: nomLangue(p.language ?? "", p.trackDescription ?? p.trackName, i + 1), langue: p.language ?? "", active: p.isSelected) } }
        signaler(.pistes(audio: decrire(l.audioTracks), sousTitres: decrire(l.textTracks)))
        if let v = l.videoTracks.first(where: \.isSelected)?.video, v.height > 0 { signaler(.images([], actuelle: CGSize(width: Double(v.width), height: Double(v.height)))) }
    }

    func remplir(_ oui: Bool) { lecteur?.videoFitMode = oui ? .larger : .smaller }

    var enPetit: Bool { dessin.enPetit }
    func rapetisser() { dessin.rapetisser() }

    fileprivate var joue: Bool { lecteur?.isPlaying == true }
    fileprivate var saute: Bool { lecteur?.isSeekable == true && duree > 0 }
    fileprivate var instant: Int64 { lecteur?.time.value?.int64Value ?? 0 }
}

/// VLC parle depuis ses propres fils : tout revient d’abord sur le fil principal.
extension PiloteVLC: VLCMediaPlayerDelegate {
    private nonisolated func surLePrincipal(_ faire: @escaping @MainActor (PiloteVLC, VLCMediaPlayer) -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated { if let l = self.lecteur { faire(self, l) } } }
    }
    nonisolated func mediaPlayerStateChanged(_ s: VLCMediaPlayerState) { surLePrincipal { $0.etat(s, $1) } }
    nonisolated func mediaPlayerBufferingChanged(_ v: Float) { surLePrincipal { $0.charge(v, $1) } }
    nonisolated func mediaPlayerTimeChanged(_: Notification) { surLePrincipal { $0.battre($1) } }
    nonisolated func mediaPlayerLengthChanged(_ ms: Int64) { surLePrincipal { $0.longueur(ms, $1) } }
    nonisolated func mediaPlayerTrackAdded(_: String, with _: VLCMedia.TrackType) { surLePrincipal { $0.pistesChangees($1) } }
    nonisolated func mediaPlayerTrackRemoved(_: String, with _: VLCMedia.TrackType) { surLePrincipal { $0.pistesChangees($1) } }
    nonisolated func mediaPlayerTrackSelected(_: VLCMedia.TrackType, selectedId _: String, unselectedId _: String) { surLePrincipal { $0.pistesChangees($1) } }
}

/// La vue où VLC dessine, et sa petite fenêtre.
final class DessinVLC: UIView, @preconcurrency VLCPictureInPictureDrawable, @preconcurrency VLCPictureInPictureMediaControlling {
    weak var pilote: PiloteVLC?
    var duree: Int64 = 0
    private(set) var enPetit = false
    private var fenetre: (any VLCPictureInPictureWindowControlling)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        (backgroundColor, isUserInteractionEnabled, autoresizingMask) = (.black, false, [.flexibleWidth, .flexibleHeight])
    }
    @available(*, unavailable) required init?(coder _: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        for v in subviews { v.frame = bounds }
    }

    func rapetisser() { enPetit ? fenetre?.stopPictureInPicture() : fenetre?.startPictureInPicture() }
    func fermerPetite() { if enPetit { fenetre?.stopPictureInPicture() } }
    func rafraichir() { fenetre?.invalidatePlaybackState() }

    func mediaController() -> (any VLCPictureInPictureMediaControlling)? { self }
    func pictureInPictureReady() -> ((any VLCPictureInPictureWindowControlling)?) -> Void {
        { [weak self] f in
            self?.fenetre = f
            f?.stateChangeEventHandler = { [weak self] oui in
                guard let self else { return }
                enPetit = oui
                if !oui { pilote?.ferme() }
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
    var remplir: Bool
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
        pilote.remplir(remplir)
    }
}
#else
/// Sans VLC, l’appli ne lit que ce que l’iPhone sait lire.
final class PiloteVLC: Pilote {
    private let signaler: (Signal) -> Void
    var rouvrir: () -> Void = {}
    var ferme: () -> Void = {}
    let enPetit = false
    init(_ s: @escaping (Signal) -> Void) { signaler = s }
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
}
struct VueVLC: View {
    let pilote: PiloteVLC
    var remplir: Bool
    var body: some View { Color.black }
}
#endif
