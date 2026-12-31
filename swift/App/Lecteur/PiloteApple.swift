import AVFoundation
import AVKit
import Combine
import MediaPlayer
import SwiftUI
import VelvoCoeur

/// Le son sort même quand l’iPhone est en silencieux.
enum SessionSon {
    /// L’iPhone met parfois un moment à donner ou à reprendre le son : l’écran n’a pas à l’attendre.
    private static let file = DispatchQueue(label: "app.velvo.son", qos: .userInitiated)

    static func ouvrir() {
        file.async {
            let s = AVAudioSession.sharedInstance()
            do { try s.setCategory(.playback, mode: .moviePlayback, policy: .longFormVideo) } catch { try? s.setCategory(.playback, mode: .moviePlayback) }
            try? s.setActive(true)
        }
    }
    static func fermer() { file.async { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) } }
}

/// Un appel, une alarme, des écouteurs que l’on débranche, l’écran que l’on éteint : la vidéo s’arrête d’elle-même.
final class Derangements {
    private var suivis: Set<AnyCancellable> = []
    /// On a quitté l’appli, ou éteint l’écran, en pleine vidéo.
    private var quittee = false

    init(_ seance: Seance, _ lecture: Lecture) {
        let n = NotificationCenter.default
        n.publisher(for: AVAudioSession.interruptionNotification).receive(on: DispatchQueue.main).sink { [weak seance, weak lecture] m in
            guard let seance, let lecture, let brut = m.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
            if AVAudioSession.InterruptionType(rawValue: brut) == .began { return seance.interrompre() }
            let propose = AVAudioSession.InterruptionOptions(rawValue: m.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0).contains(.shouldResume)
            Task {
                // Après un appel, l’appli met un instant à revenir à l’écran. Si l’on est parti ailleurs, la vidéo attend.
                try? await Task.sleep(for: .seconds(1))
                seance.finInterruption(reprendre: propose && (UIApplication.shared.applicationState != .background || lecture.enPetit || lecture.arrierePlan))
            }
        }.store(in: &suivis)
        // Sans cela, le son passerait d’un coup sur le haut-parleur.
        n.publisher(for: AVAudioSession.routeChangeNotification).receive(on: DispatchQueue.main).sink { [weak seance] m in
            guard let brut = m.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt, let seance, seance.joue else { return }
            if AVAudioSession.RouteChangeReason(rawValue: brut) == .oldDeviceUnavailable { seance.basculer() }
        }.store(in: &suivis)
        // On quitte l’appli, ou l’on éteint l’écran : le son continue si on l’a choisi, sinon la vidéo attend. Une radio, une télé, la petite fenêtre continuent.
        n.publisher(for: UIApplication.didEnterBackgroundNotification).sink { [weak self, weak seance, weak lecture] _ in
            guard let self, let seance, let lecture, seance.joue, seance.image != nil || seance.phase == .chargement, !seance.surTele else { return }
            if !lecture.rapetisse { return partir(seance, lecture) }
            // On vient de demander la petite fenêtre : elle met un instant à s’ouvrir.
            let appli = UIApplication.shared, sursis = appli.beginBackgroundTask(expirationHandler: nil)
            Task {
                try? await Task.sleep(for: .seconds(2))
                if appli.applicationState == .background { partir(seance, lecture) }
                appli.endBackgroundTask(sursis)
            }
        }.store(in: &suivis)
        // Au retour, un film attend qu’on le relance ; une chaîne, elle, a continué.
        n.publisher(for: UIApplication.willEnterForegroundNotification).sink { [weak self, weak seance, weak lecture] _ in
            lecture?.montrerImage()
            guard let self, quittee else { return }
            quittee = false
            if let seance, seance.enDirect, !seance.joue { seance.versDirect() }
        }.store(in: &suivis)
        #if DEBUG
        if let f = ProcessInfo.processInfo.environment["VELVO_ARRIVE"] { Self.imiter(f) }
        #endif
    }

    private func partir(_ seance: Seance, _ lecture: Lecture) {
        if lecture.enPetit { return }
        if lecture.arrierePlan { return lecture.cacherImage() }
        // « Lecture », sur l’écran verrouillé, la reprend pour qui veut seulement l’écouter.
        quittee = true
        if seance.joue { seance.basculer() }
    }

    #if DEBUG
    /// Un iPhone simulé ne reçoit pas d’appel et n’a pas d’écouteurs : les essais écrivent dans ce fichier ce qui est censé arriver.
    private static func imiter(_ fichier: String) {
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard let quoi = try? String(contentsOfFile: fichier, encoding: .utf8) else { continue }
                try? FileManager.default.removeItem(atPath: fichier)
                let n = NotificationCenter.default
                switch quoi {
                case "appel": n.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
                case "raccroche": n.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue, AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue])
                case "debranche": n.post(name: AVAudioSession.routeChangeNotification, object: nil, userInfo: [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue])
                default: break
                }
            }
        }
    }
    #endif
}

/// Le lecteur de l’iPhone : AirPlay, image dans l’image, Dolby et HDR.
final class PiloteApple: NSObject, Pilote, AVPictureInPictureControllerDelegate {
    let lecteur = AVPlayer()
    let calque: AVPlayerLayer
    private let signaler: (Signal) -> Void
    private var suivis: Set<AnyCancellable> = []
    private var parVideo: Set<AnyCancellable> = []
    private var horloge: Any?
    private var depart = 0.0
    private var voulue = 1.0
    private var maximum: CGSize?
    private var pret = false
    private var veut = false
    /// Battements de son passés sans image ; `nil` : elle est venue, ou on ne l’attend plus.
    private var noir: Int?
    private var figee = ImageFigee()
    private var battements = 0
    private var petite: AVPictureInPictureController?
    private var ouverture: Task<Void, Never>?
    private var pauseLongue: Task<Void, Never>?
    private var teleFinie: Task<Void, Never>?
    private var groupes: (audio: AVMediaSelectionGroup?, textes: AVMediaSelectionGroup?)
    /// Il s’arrête parfois encore quand on passe de lui à nous.
    weak var vlc: PiloteVLC?
    private var attente: Task<Void, Never>?
    private var reveil: Task<Void, Never>?
    /// Cette vidéo a déjà dû être rouverte.
    private var rouverte = false
    /// Appelé quand l’utilisateur rouvre l’appli depuis la petite fenêtre, et quand il la ferme.
    var rouvrir: () -> Void = {}
    var ferme: () -> Void = {}

    init(_ s: @escaping (Signal) -> Void) {
        signaler = s
        calque = AVPlayerLayer(player: lecteur)
        super.init()
        lecteur.allowsExternalPlayback = true
        lecteur.usesExternalPlaybackWhileExternalScreenIsActive = true
        lecteur.appliesMediaSelectionCriteriaAutomatically = false
        // Quitter l’appli ne l’arrête pas d’office : c’est à nous de le dire, selon le réglage.
        lecteur.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
        (calque.videoGravity, calque.masksToBounds) = (.resizeAspect, true)
        horloge = lecteur.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: .main) { [weak self] t in MainActor.assumeIsolated { self?.battre(t.seconds) } }
        lecteur.publisher(for: \.timeControlStatus).receive(on: DispatchQueue.main).sink { [weak self] in self?.etat($0) }.store(in: &suivis)
        lecteur.publisher(for: \.isExternalPlaybackActive).removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] in self?.versTele($0) }.store(in: &suivis)
        #if DEBUG
        if let f = ProcessInfo.processInfo.environment["VELVO_JOURNAL"] { tenirJournal(f) }
        #endif
    }

    #if DEBUG
    /// Seconde par seconde, ce que fait le lecteur : de quoi savoir, dans un essai où l’image se fige, qui s’est arrêté.
    private func tenirJournal(_ fichier: String) {
        Task { [weak self] in
            if !FileManager.default.fileExists(atPath: fichier) { FileManager.default.createFile(atPath: fichier, contents: nil) }
            guard let h = FileHandle(forWritingAtPath: fichier) else { return }
            while let self {
                if let i = lecteur.currentItem {
                    // Surtout pas `accessLog()`, qui bloque l’appli plusieurs secondes.
                    let charge = i.loadedTimeRanges.last?.timeRangeValue.end.seconds ?? 0
                    let images = i.tracks.first { $0.assetTrack?.mediaType == .video }?.currentVideoFrameRate ?? -1
                    // Reste la même tant que rien, au-dessus de l’image, n’a arrêté le temps.
                    let decalage = calque.convertTime(CACurrentMediaTime(), from: nil) - CACurrentMediaTime()
                    let ligne = String(format: "%@ etat=%d taux=%.2f position=%.1f charge=%.1f images=%.0f montre=%d decalage=%.1f taille=%.0fx%.0f secours=%d\n", Date.now.formatted(.iso8601.time(includingFractionalSeconds: false)), lecteur.timeControlStatus.rawValue, lecteur.rate, i.currentTime().seconds, charge, images, calque.isReadyForDisplay ? 1 : 0, decalage, calque.bounds.width, calque.bounds.height, figee.secours)
                    _ = try? h.seekToEnd()
                    try? h.write(contentsOf: Data(ligne.utf8))
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
    #endif

    // MARK: Ordres

    func charger(_ e: Essai, depart: Double) {
        rouverte = false
        ouvrir(e, depart)
    }
    private func ouvrir(_ e: Essai, _ depart: Double) {
        vider(garderPetite: true)
        guard let u = URL(string: e.adresse) else { return signaler(.erreur) }
        self.depart = depart
        (veut, noir, figee) = (true, 0, ImageFigee())
        let i = AVPlayerItem(asset: AVURLAsset(url: u, options: e.entetes.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": e.entetes]))
        i.audioTimePitchAlgorithm = .timeDomain
        if let maximum { i.preferredMaximumResolution = maximum }
        i.publisher(for: \.status).receive(on: DispatchQueue.main).sink { [weak self, weak i] s in if let self, let i, i === lecteur.currentItem { statut(s, i) } }.store(in: &parVideo)
        i.publisher(for: \.presentationSize).removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.direImages() }.store(in: &parVideo)
        let n = NotificationCenter.default
        n.publisher(for: AVPlayerItem.didPlayToEndTimeNotification, object: i).receive(on: DispatchQueue.main).sink { [weak self] _ in self?.signaler(.fin) }.store(in: &parVideo)
        n.publisher(for: AVPlayerItem.failedToPlayToEndTimeNotification, object: i).receive(on: DispatchQueue.main).sink { [weak self] _ in self?.signaler(.erreur) }.store(in: &parVideo)
        n.publisher(for: AVPlayerItem.mediaSelectionDidChangeNotification, object: i).receive(on: DispatchQueue.main).sink { [weak self] _ in self?.direPistes() }.store(in: &parVideo)
        guard let vlc, vlc.part else { return demarrer(i, e) }
        // En s’arrêtant, VLC coupe le son de toute l’appli.
        attente = Task {
            await vlc.partir()
            if !Task.isCancelled { demarrer(i, e) }
        }
    }
    private func demarrer(_ i: AVPlayerItem, _ e: Essai) {
        SessionSon.ouvrir()
        lecteur.replaceCurrentItem(with: i)
        lecteur.defaultRate = Float(voulue)
        // Une pause a pu être demandée entre-temps.
        if veut { lecteur.play() }
        if #unavailable(iOS 27), e.hls, let a = i.asset as? AVURLAsset { reveiller(i, a, e) }
    }
    /// Sous iOS 26, quand un serveur met plus longtemps à donner la liste d’une chaîne que ne dure un de ses morceaux, l’iPhone la redemande aussitôt, reçoit la même et n’avance plus.
    /// Le serveur, lui, est désormais prêt : il suffit de rouvrir.
    private func reveiller(_ i: AVPlayerItem, _ a: AVURLAsset, _ e: Essai) {
        let demande = ContinuousClock.now
        reveil = Task {
            // Cette question trouve sa réponse dans la liste : elle arrive en même temps.
            guard (try? await a.load(.variants)) != nil, !rouverte else { return }
            let retard = ContinuousClock.now - demande
            try? await Task.sleep(for: .seconds(1))
            // L’iPhone conseille de rester trois morceaux derrière le direct.
            let conseil = i.recommendedTimeOffsetFromLive.seconds, morceau = conseil.isFinite && conseil > 0 ? conseil / 3 : 4
            guard !Task.isCancelled, i === lecteur.currentItem, !pret, i.loadedTimeRanges.isEmpty, retard > .seconds(morceau * 0.9) else { return }
            rouverte = true
            let enPause = !veut
            ouvrir(e, depart)
            if enPause { pause() }
        }
    }

    func lire() {
        veut = true
        SessionSon.ouvrir()
        lecteur.defaultRate = Float(voulue)
        lecteur.play()
    }
    func pause() {
        veut = false
        lecteur.pause()
    }
    func aller(_ s: Double) { lecteur.seek(to: CMTime(seconds: s, preferredTimescale: 600), toleranceBefore: CMTime(value: 1, timescale: 2), toleranceAfter: CMTime(value: 1, timescale: 2)) }
    func muet(_ oui: Bool) { lecteur.isMuted = oui }
    func vitesse(_ v: Double) {
        voulue = v
        lecteur.defaultRate = Float(v)
        if lecteur.rate != 0 { lecteur.rate = Float(v) }
    }
    func image(_ max: CGSize?) {
        maximum = max
        lecteur.currentItem?.preferredMaximumResolution = max ?? .zero
    }
    func audio(_ id: String) {
        guard let g = groupes.audio, let i = Int(id), g.options.indices.contains(i) else { return }
        lecteur.currentItem?.select(g.options[i], in: g)
    }
    func sousTitre(_ id: String?) {
        guard let g = groupes.textes else { return }
        lecteur.currentItem?.select(id.flatMap(Int.init).flatMap { g.options.indices.contains($0) ? g.options[$0] : nil }, in: g)
    }
    func vider() { vider(garderPetite: false) }

    private func vider(garderPetite: Bool) {
        parVideo.removeAll()
        attente?.cancel()
        reveil?.cancel()
        pauseLongue?.cancel()
        (pret, veut, depart, groupes) = (false, false, 0, (nil, nil))
        if !garderPetite, petite?.isPictureInPictureActive == true { petite?.stopPictureInPicture() }
        lecteur.pause()
        lecteur.replaceCurrentItem(with: nil)
    }

    // MARK: Ce que dit le lecteur

    private func statut(_ s: AVPlayerItem.Status, _ i: AVPlayerItem) {
        switch s {
        case .failed: signaler(.erreur)
        case .readyToPlay where !pret:
            pret = true
            if depart > 0 { aller(depart) }
            signaler(.pret)
            Task { await lirePistes(i) }
        default: break
        }
    }

    private func etat(_ s: AVPlayer.TimeControlStatus) {
        pauseLongue?.cancel()
        guard pret else { return }
        switch s {
        case .playing:
            veut = true
            signaler(.joue(true))
            signaler(.pret)
        case .waitingToPlayAtSpecifiedRate: signaler(.attente)
        case .paused:
            // Une vraie pause dure : le lecteur s’arrête aussi un instant quand il change de piste ou de position.
            pauseLongue = Task {
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled, lecteur.timeControlStatus == .paused, lecteur.currentItem != nil {
                    veut = false
                    signaler(.joue(false))
                }
            }
        @unknown default: break
        }
    }

    private func versTele(_ oui: Bool) {
        teleFinie?.cancel()
        if oui { return signaler(.tele(true)) }
        // Entre deux vidéos, AirPlay s’interrompt un instant.
        teleFinie = Task {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { signaler(.tele(false)) }
        }
    }

    private func battre(_ t: Double) {
        guard pret, let i = lecteur.currentItem, t.isFinite else { return }
        let charge = i.loadedTimeRanges.map(\.timeRangeValue).filter { $0.start.seconds <= t + 1 }.map(\.end.seconds).max() ?? t
        let d = i.duration.seconds
        signaler(.temps(position: t, charge: charge, duree: d.isFinite ? d : 0))
        guetterImage(i)
        battements += 1
        // Un coup d’œil par seconde suffit.
        if noir == nil, battements % 4 == 0 { guetterMouvement(i, t) }
    }

    /// H.265 en morceaux TS, MPEG-2 : l’iPhone en joue le son et laisse l’écran noir, sans un mot.
    private func guetterImage(_ i: AVPlayerItem) {
        guard let n = noir else { return }
        if i.presentationSize != .zero { return noir = nil }
        // Sur une télé ou écran éteint, l’absence d’image ne prouve rien.
        if lecteur.timeControlStatus != .playing || lecteur.isExternalPlaybackActive || UIApplication.shared.applicationState != .active { return }
        // Une piste d’image est annoncée : elle a droit à plus de temps.
        let annoncee = i.tracks.contains { $0.assetTrack?.mediaType == .video }
        noir = n + 1
        if n >= (annoncee ? 24 : 8) {
            noir = nil
            signaler(.sansImage)
        }
    }

    /// Le son continue parfois sur une image qui ne bouge plus.
    private func guetterMouvement(_ i: AVPlayerItem, _ t: Double) {
        // Ailleurs que dans le lecteur, l’absence d’images ne prouve rien.
        let ici = calque.superlayer != nil && calque.player != nil && !enPetit && !lecteur.isExternalPlaybackActive && UIApplication.shared.applicationState == .active
        guard ici, lecteur.timeControlStatus == .playing, let p = i.tracks.first(where: { $0.assetTrack?.mediaType == .video }) else { return figee.oublier() }
        switch figee.regarder(position: t, images: Double(p.currentVideoFrameRate), le: .now) {
        case .rattacher:
            calque.player = nil
            calque.player = lecteur
        case .repartir: aller(t)
        case nil: break
        }
    }

    private func lirePistes(_ i: AVPlayerItem) async {
        let a = try? await i.asset.loadMediaSelectionGroup(for: .audible), t = try? await i.asset.loadMediaSelectionGroup(for: .legible)
        guard i === lecteur.currentItem else { return }
        groupes = (a, t)
        direPistes()
        direImages()
    }

    private func direPistes() {
        guard let i = lecteur.currentItem else { return }
        func decrire(_ g: AVMediaSelectionGroup?) -> [Piste] {
            guard let g else { return [] }
            let choisie = i.currentMediaSelection.selectedMediaOption(in: g)
            return g.options.enumerated().compactMap { n, o in
                // Les sous-titres forcés suivent la langue parlée : ils ne se choisissent pas.
                if o.hasMediaCharacteristic(.containsOnlyForcedSubtitles) { return nil }
                let code = o.extendedLanguageTag ?? o.locale?.identifier ?? ""
                return Piste(id: String(n), nom: nomLangue(code, o.displayName, n + 1), langue: code, active: o == choisie)
            }
        }
        signaler(.pistes(audio: decrire(groupes.audio), sousTitres: decrire(groupes.textes)))
    }

    private func direImages() {
        guard let i = lecteur.currentItem else { return }
        let actuelle = i.presentationSize == .zero ? nil : i.presentationSize
        guard let a = i.asset as? AVURLAsset else { return }
        Task {
            var tailles: [CGSize] = []
            for v in (try? await a.load(.variants)) ?? [] { if let t = v.videoAttributes?.presentationSize, t.height > 0, !tailles.contains(t) { tailles.append(t) } }
            if i === lecteur.currentItem { signaler(.images(tailles.count > 1 ? tailles.sorted { $0.height > $1.height } : [], actuelle: actuelle)) }
        }
    }

    // MARK: Petite fenêtre

    var peutRapetisser: Bool { AVPictureInPictureController.isPictureInPictureSupported() }
    var enPetit: Bool { petite?.isPictureInPictureActive == true }

    /// La petite fenêtre n’existe pas tant que l’on n’a pas touché son bouton : quitter l’appli ne peut donc pas l’ouvrir.
    func rapetisser() {
        if enPetit { return fermerPetite() }
        ouverture?.cancel()
        guard peutRapetisser, let p = AVPictureInPictureController(playerLayer: calque) else { return }
        p.delegate = self
        p.canStartPictureInPictureAutomaticallyFromInline = false
        petite = p
        ouverture = Task {
            // Tout juste créée, il lui faut un instant avant de pouvoir s’ouvrir.
            for _ in 0..<40 where !p.isPictureInPicturePossible {
                try? await Task.sleep(for: .milliseconds(50))
                if Task.isCancelled { return }
            }
            if p.isPictureInPicturePossible { p.startPictureInPicture() } else { petite = nil }
        }
    }
    /// Refermée, ou jamais ouverte.
    private func oublierPetite() { Task { if !enPetit { petite = nil } } }
    func fermerPetite() { if enPetit { petite?.stopPictureInPicture() } }

    /// Hors de l’appli, seul le son compte : une image encore accrochée à l’écran l’arrêterait.
    func cacher() { if !enPetit, !lecteur.isExternalPlaybackActive { calque.player = nil } }
    func montrer() { if calque.player !== lecteur { calque.player = lecteur } }

    nonisolated func pictureInPictureController(_: AVPictureInPictureController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler fini: @escaping (Bool) -> Void) {
        MainActor.assumeIsolated { rouvrir() }
        fini(true)
    }
    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_: AVPictureInPictureController) {
        MainActor.assumeIsolated {
            ferme()
            oublierPetite()
        }
    }
    nonisolated func pictureInPictureController(_: AVPictureInPictureController, failedToStartPictureInPictureWithError _: any Error) { MainActor.assumeIsolated { oublierPetite() } }
}

extension UIView {
    /// Rangée en bas, l’image épouse les coins gauches de sa barre ; à droite, elle touche le titre.
    func arrondirAGauche(_ r: CGFloat) {
        if layer.cornerRadius == r { return }
        layer.maskedCorners = [.layerMinXMinYCorner, .layerMinXMaxYCorner]
        (layer.cornerRadius, layer.cornerCurve, layer.masksToBounds) = (r, .continuous, true)
    }
}

/// L’image du lecteur de l’iPhone.
struct VueApple: UIViewRepresentable {
    let pilote: PiloteApple
    var format: Format
    var arrondi: CGFloat = 0
    /// Elle attend que le lecteur soit en place.
    var accrochee = true

    final class Vue: UIView {
        var calque: AVPlayerLayer?
        var format = Format.entiere
        override func layoutSubviews() {
            super.layoutSubviews()
            // Quand l’écran tourne, l’image l’accompagne ; sinon elle prend sa place d’un coup.
            poser(UIView.inheritedAnimationDuration)
        }
        func poser(_ duree: Double) {
            let p = bounds.isEmpty ? nil : format.proportions(dans: bounds.size)
            CATransaction.begin()
            if duree > 0 { CATransaction.setAnimationDuration(duree) } else { CATransaction.setDisableActions(true) }
            calque?.videoGravity = p != nil ? .resize : format == .remplir ? .resizeAspectFill : .resizeAspect
            calque?.frame = p.map { AVMakeRect(aspectRatio: $0, insideRect: bounds) } ?? bounds
            CATransaction.commit()
        }
    }

    func makeUIView(context: Context) -> Vue {
        let v = Vue()
        (v.calque, v.backgroundColor) = (pilote.calque, .black)
        return v
    }
    func updateUIView(_ v: Vue, context: Context) {
        switch (accrochee, pilote.calque.superlayer === v.layer) {
        case (true, false): v.layer.addSublayer(pilote.calque)
        case (false, true): pilote.calque.removeFromSuperlayer()
        default: break
        }
        if v.format != format {
            v.format = format
            v.poser(context.transaction.animation == nil ? 0 : 0.3)
        }
        v.setNeedsLayout()
        context.animate { v.arrondirAGauche(arrondi) }
    }
}

/// Le titre, l’image et les commandes sur l’écran verrouillé, dans le centre de contrôle et sur les écouteurs.
final class EcranVerrouille {
    private unowned let lecture: Lecture
    private var pose = false
    private var suivi: Task<Void, Never>?
    private var pochette: (adresse: String, image: MPMediaItemArtwork)?

    init(_ l: Lecture) { lecture = l }

    func activer() {
        SessionSon.ouvrir()
        poser()
        suivi?.cancel()
        suivi = Task { [weak self] in
            while !Task.isCancelled {
                self?.dire()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func eteindre() {
        suivi?.cancel()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        SessionSon.fermer()
    }

    private func poser() {
        if pose { return }
        pose = true
        let c = MPRemoteCommandCenter.shared()
        // Rien ne promet que ces ordres arrivent par le fil principal.
        func ordre(_ o: MPRemoteCommand, _ faire: @escaping @MainActor (Seance) -> Void) {
            o.addTarget { @Sendable [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let l = self?.lecture else { return }
                    l.dehors()
                    faire(l.seance)
                }
                return .success
            }
        }
        ordre(c.playCommand) { if !$0.joue { $0.basculer() } }
        ordre(c.pauseCommand) { if $0.joue { $0.basculer() } }
        ordre(c.togglePlayPauseCommand) { $0.basculer() }
        (c.skipForwardCommand.preferredIntervals, c.skipBackwardCommand.preferredIntervals) = ([10], [10])
        ordre(c.skipForwardCommand) { $0.sauter(10) }
        ordre(c.skipBackwardCommand) { $0.sauter(-10) }
        c.changePlaybackPositionCommand.addTarget { @Sendable [weak self] e in
            guard let t = (e as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor [weak self] in self?.lecture.seance.aller(t) }
            return .success
        }
        for (o, pas) in [(c.nextTrackCommand, 1), (c.previousTrackCommand, -1)] {
            o.addTarget { @Sendable [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let l = self?.lecture else { return }
                    l.dehors()
                    if l.seance.enDirect { l.zapper(pas) } else if pas == 1 { l.passerAuSuivant() } else { l.seance.aller(0) }
                }
                return .success
            }
        }
    }

    private func dire() {
        let s = lecture.seance, c = MPRemoteCommandCenter.shared()
        guard let m = s.media else { return }
        (c.skipForwardCommand.isEnabled, c.skipBackwardCommand.isEnabled, c.changePlaybackPositionCommand.isEnabled) = (!s.enDirect, !s.enDirect, !s.enDirect)
        (c.nextTrackCommand.isEnabled, c.previousTrackCommand.isEnabled) = (s.enDirect || m.suivant != nil, s.enDirect)
        var i: [String: Any] = [MPMediaItemPropertyTitle: m.titre, MPNowPlayingInfoPropertyIsLiveStream: s.enDirect, MPNowPlayingInfoPropertyPlaybackRate: s.joue ? s.vitesse : 0, MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue]
        i[MPMediaItemPropertyArtist] = m.sousTitre
        if !s.enDirect { (i[MPNowPlayingInfoPropertyElapsedPlaybackTime], i[MPMediaItemPropertyPlaybackDuration]) = (s.position, s.duree) }
        if let a = m.image {
            if pochette?.adresse == a { i[MPMediaItemPropertyArtwork] = pochette?.image } else {
                Task {
                    guard let p = await Images.partage.charger(aLaTaille(a, .affiche), 600, logo: false), lecture.seance.media?.image == a else { return }
                    let image = p.image
                    pochette = (a, MPMediaItemArtwork(boundsSize: image.size) { @Sendable _ in image })
                }
            }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = i
    }
}
