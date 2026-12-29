import Foundation
import VelvoCoeur
#if canImport(GoogleCast)
import GoogleCast

/// Le Chromecast, par le module de Google. Il parle toujours depuis le fil principal.
@Observable final class LienGoogle: NSObject, LienTele, GCKDiscoveryManagerListener, GCKSessionManagerListener, GCKRemoteMediaClientListener {
    /// Les télés trouvées sur le Wi-Fi.
    private(set) var appareils: [Appareil] = []
    static let present = true
    @ObservationIgnored private let signaler: (SignalTele) -> Void
    @ObservationIgnored private var demarre = false
    @ObservationIgnored private var horloge: Task<Void, Never>?
    /// On quitte une télé pour une autre : ce n’est pas une coupure.
    @ObservationIgnored private var liberee: CheckedContinuation<Void, any Error>?
    @ObservationIgnored private var dernier = Dernier()
    @ObservationIgnored private var ordres: [ObjectIdentifier: Ordre] = [:]

    private struct Dernier: Equatable { var cle: String?, etat = GCKMediaPlayerState.unknown, raison = GCKMediaPlayerIdleReason.none, pistes = 0, actives: [NSNumber] = [], volume: Float = -1 }
    private struct Rate: Error {}

    init(_ s: @escaping (SignalTele) -> Void) {
        signaler = s
        super.init()
    }

    private var sessions: GCKSessionManager { GCKCastContext.sharedInstance().sessionManager }
    private var client: GCKRemoteMediaClient? { sessions.currentCastSession?.remoteMediaClient }

    /// La recherche demande l’accès au réseau local : seulement quand on veut projeter.
    private func demarrer() {
        if demarre { return }
        demarre = true
        let o = GCKCastOptions(discoveryCriteria: GCKDiscoveryCriteria(applicationID: kGCKDefaultMediaReceiverApplicationID))
        (o.disableDiscoveryAutostart, o.disableAnalyticsLogging, o.physicalVolumeButtonsWillControlDeviceVolume) = (true, true, true)
        // iOS endort l’appli quand on la quitte : la liaison se met en pause avec elle, puis reprend, sans que la télé s’arrête.
        (o.suspendSessionsWhenBackgrounded, o.stopReceiverApplicationWhenEndingSession) = (true, true)
        o.startDiscoveryAfterFirstTapOnCastButton = false
        GCKCastContext.setSharedInstanceWith(o)
        sessions.add(self)
        GCKCastContext.sharedInstance().discoveryManager.add(self)
    }

    func chercher() {
        demarrer()
        GCKCastContext.sharedInstance().discoveryManager.startDiscovery()
        didUpdateDeviceList()
    }
    func arreterRecherche() { if demarre { GCKCastContext.sharedInstance().discoveryManager.stopDiscovery() } }

    func didUpdateDeviceList() {
        let d = GCKCastContext.sharedInstance().discoveryManager
        appareils = (0..<d.deviceCount).map { d.device(at: $0) }.filter { $0.hasCapabilities(.videoOut) }.map { Appareil(id: $0.uniqueID, nom: $0.friendlyName ?? "Télé") }
    }

    // MARK: Ordres

    func connecter(_ id: String) async throws {
        demarrer()
        if sessions.currentCastSession != nil {
            // Google refuse une nouvelle télé tant que la précédente n’est pas libérée.
            let patience = Task {
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled { liberer(Rate()) }
            }
            defer { patience.cancel() }
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, any Error>) in
                liberee = c
                sessions.endSessionAndStopCasting(true)
            }
        }
        guard let d = GCKCastContext.sharedInstance().discoveryManager.device(withUniqueID: id), sessions.startSession(with: d) else { throw Rate() }
    }
    private func liberer(_ e: (any Error)?) {
        guard let c = liberee else { return }
        liberee = nil
        if let e { c.resume(throwing: e) } else { c.resume() }
    }

    func quitter() { if demarre { sessions.endSessionAndStopCasting(true) } }

    func charger(_ v: VideoTele) async throws {
        guard let u = URL(string: v.essai.adresse) else { throw Rate() }
        let b = GCKMediaInformationBuilder(contentURL: u)
        (b.contentID, b.contentType, b.streamType) = (v.essai.adresse, v.essai.type, v.direct ? .live : .buffered)
        let m = GCKMediaMetadata(metadataType: .generic)
        m.setString(v.titre, forKey: kGCKMetadataKeyTitle)
        if let s = v.sousTitre { m.setString(s, forKey: kGCKMetadataKeySubtitle) }
        if let i = v.image, i.lowercased().hasPrefix("http"), let u = URL(string: i) { m.addImage(GCKImage(url: u, width: 480, height: 720)) }
        (b.metadata, b.customData) = (m, ["cle": v.cle])
        if v.essai.type.contains("mpegurl") { (b.hlsSegmentFormat, b.hlsVideoSegmentFormat) = (.TS, .MPEG2_TS) }
        let r = GCKMediaLoadRequestDataBuilder()
        (r.mediaInformation, r.autoplay) = (b.build(), true)
        if !v.direct { r.startTime = v.depart }
        if v.vitesse != 1 { r.playbackRate = Float(v.vitesse) }
        try await attendre(client?.loadMedia(with: r.build()))
    }
    func lire() { client?.play() }
    func pause() { client?.pause() }
    func aller(_ s: Double) {
        let o = GCKMediaSeekOptions()
        o.interval = s
        client?.seek(with: o)
    }
    func volume(_ v: Double) { sessions.currentCastSession?.setDeviceVolume(Float(v)) }
    func pistes(_ ids: [String]) { client?.setActiveTrackIDs(ids.compactMap { Int($0).map(NSNumber.init) }) }
    func vitesse(_ v: Double) async throws { try await attendre(client?.setPlaybackRate(Float(v))) }

    /// Attend la réponse de la télé à cet ordre.
    private final class Ordre: NSObject, GCKRequestDelegate {
        var suite: CheckedContinuation<Void, any Error>?
        var fini: () -> Void = {}
        private func repondre(_ e: (any Error)?) {
            if let e { suite?.resume(throwing: e) } else { suite?.resume() }
            suite = nil
            fini()
        }
        nonisolated func requestDidComplete(_: GCKRequest) { MainActor.assumeIsolated { repondre(nil) } }
        nonisolated func request(_: GCKRequest, didFailWithError e: GCKError) { MainActor.assumeIsolated { repondre(Rate()) } }
        nonisolated func request(_: GCKRequest, didAbortWith r: GCKRequestAbortReason) { MainActor.assumeIsolated { repondre(r == .replaced ? nil : Rate()) } }
    }
    private func attendre(_ r: GCKRequest?) async throws {
        guard let r else { throw Rate() }
        let o = Ordre(), cle = ObjectIdentifier(o)
        ordres[cle] = o
        o.fini = { [weak self] in self?.ordres[cle] = nil }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, any Error>) in
            o.suite = c
            r.delegate = o
        }
    }

    // MARK: Ce que dit la télé

    private func suivre(_ s: GCKCastSession) {
        dernier = Dernier()
        signaler(.connecte(Appareil(id: s.device.uniqueID, nom: s.device.friendlyName ?? "Télé"), volume: Double(s.currentDeviceVolume)))
        horloge?.cancel()
        horloge = Task { [weak self] in
            var n = 0
            // Le module ne prévient pas de tous les changements : on relit son état, gardé à jour en mémoire.
            while !Task.isCancelled {
                self?.relire(temps: n % 3 == 0)
                n += 1
                try? await Task.sleep(for: .milliseconds(330))
            }
        }
    }

    private func relire(temps: Bool) {
        guard let session = sessions.currentCastSession, let c = session.remoteMediaClient else { return }
        if session.currentDeviceVolume != dernier.volume {
            if dernier.volume >= 0 { signaler(.volume(Double(session.currentDeviceVolume))) }
            dernier.volume = session.currentDeviceVolume
        }
        guard let s = c.mediaStatus else { return }
        let info = s.mediaInformation, pistes = info?.mediaTracks ?? [], actives = s.activeTrackIDs ?? []
        let cle = (info?.customData as? [String: Any])?["cle"] as? String
        let autre = cle != dernier.cle
        if autre, let cle { signaler(.media(cle: cle)) }
        if !pistes.isEmpty, pistes.count != dernier.pistes || actives != dernier.actives {
            func decrire(_ type: GCKMediaTrackType) -> [Piste] {
                pistes.filter { $0.type == type }.enumerated().map { i, p in Piste(id: String(p.identifier), nom: nomLangue(p.languageCode ?? "", p.name ?? "", i + 1), langue: p.languageCode ?? "", active: actives.contains(NSNumber(value: p.identifier))) }
            }
            signaler(.pistes(audio: decrire(.audio), sousTitres: decrire(.text)))
        }
        if autre || s.playerState != dernier.etat || s.idleReason != dernier.raison {
            switch s.playerState {
            case .playing: signaler(.joue)
            case .paused: signaler(.pause)
            case .loading, .buffering: signaler(.charge)
            case .idle where s.idleReason == .finished: signaler(.fin)
            case .idle where s.idleReason == .error: signaler(.erreur)
            default: break
            }
        }
        (dernier.cle, dernier.etat, dernier.raison, dernier.pistes, dernier.actives) = (cle, s.playerState, s.idleReason, pistes.count, actives)
        if temps, s.playerState == .playing || s.playerState == .paused {
            let d = info?.streamDuration ?? 0
            signaler(.temps(position: c.approximateStreamPosition(), duree: d.isFinite ? d : 0))
        }
    }

    private func perdre() {
        horloge?.cancel()
        if liberee != nil { return liberer(nil) }
        signaler(.deconnecte)
    }

    func sessionManager(_: GCKSessionManager, didStart s: GCKCastSession) { suivre(s) }
    func sessionManager(_: GCKSessionManager, didResumeCastSession s: GCKCastSession) { suivre(s) }
    func sessionManager(_: GCKSessionManager, didEnd _: GCKCastSession, withError _: (any Error)?) { perdre() }
    func sessionManager(_: GCKSessionManager, didFailToStart _: GCKCastSession, withError _: any Error) { perdre() }
}
#else
/// Sans le module de Google : AirPlay reste disponible.
@Observable final class LienGoogle: LienTele {
    let appareils: [Appareil] = []
    static let present = false
    private struct Absent: Error {}
    init(_: @escaping (SignalTele) -> Void) {}
    func chercher() {}
    func arreterRecherche() {}
    func connecter(_: String) async throws { throw Absent() }
    func quitter() {}
    func charger(_: VideoTele) async throws { throw Absent() }
    func lire() {}
    func pause() {}
    func aller(_: Double) {}
    func volume(_: Double) {}
    func pistes(_: [String]) {}
    func vitesse(_: Double) async throws { throw Absent() }
}
#endif
