import Foundation
import Observation

// Une vidéo lue par un Chromecast : ce qu’on lui envoie, ce qu’il répond, la reprise et l’épisode suivant.
// Ne connaît pas le module de Google : il parle à un `LienTele`, branché ailleurs.

public struct Appareil: Sendable, Hashable, Identifiable {
    public var id: String
    public var nom: String
    public init(id: String, nom: String) { (self.id, self.nom) = (id, nom) }
}

public struct VideoTele: Sendable, Equatable {
    public var essai: EssaiTele
    /// Voyage avec la vidéo, pour la reconnaître en rouvrant l’appli.
    public var cle: String
    public var direct: Bool
    public var depart: Double
    public var vitesse: Double
    public var titre: String
    public var sousTitre: String?
    public var image: String?
}

/// Les ordres que comprend un Chromecast.
@MainActor public protocol LienTele: AnyObject {
    func connecter(_ id: String) async throws
    /// Arrête aussi la vidéo sur la télé.
    func quitter()
    func charger(_ v: VideoTele) async throws
    func lire()
    func pause()
    func aller(_ secondes: Double)
    /// De 0 à 1.
    func volume(_ v: Double)
    func pistes(_ ids: [String])
    func vitesse(_ v: Double) async throws
}

public enum SignalTele: Sendable {
    case connecte(Appareil, volume: Double)
    case deconnecte, fin, erreur
    case media(cle: String)
    case charge, joue, pause
    case temps(position: Double, duree: Double)
    case volume(Double)
    case pistes(audio: [Piste], sousTitres: [Piste])
}

@MainActor @Observable public final class Tele {
    public enum Connexion: Sendable { case aucune, enCours, faite }

    public struct Dehors {
        public var lien: any LienTele
        public var essais: (Media) -> [EssaiTele]
        public var noter: (Media, Double, Double) -> Void
        /// L’épisode d’après, prêt à être lancé.
        public var suivant: (Media) -> Media?
        /// La vidéo que la télé passe déjà, d’après sa clé.
        public var retrouver: @MainActor (String) async -> Media?
        /// Comme sur l’iPhone : les langues voulues partout, et celles choisies à la main pour cette vidéo.
        public var langues: () -> Langues
        public var choisies: (Media) -> Langues
        public var retenir: (Media, Langues) -> Void
        public var maintenant: () -> Date
        public var dormir: (Double) async throws -> Void

        public init(lien: any LienTele, essais: @escaping (Media) -> [EssaiTele], noter: @escaping (Media, Double, Double) -> Void, suivant: @escaping (Media) -> Media?, retrouver: @escaping @MainActor (String) async -> Media?, langues: @escaping () -> Langues, choisies: @escaping (Media) -> Langues, retenir: @escaping (Media, Langues) -> Void, maintenant: @escaping () -> Date = { Date() }, dormir: @escaping (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
            (self.lien, self.essais, self.noter, self.suivant) = (lien, essais, noter, suivant)
            (self.langues, self.choisies, self.retenir) = (langues, choisies, retenir)
            (self.retrouver, self.maintenant, self.dormir) = (retrouver, maintenant, dormir)
        }
    }

    public private(set) var connexion = Connexion.aucune
    public private(set) var appareil: Appareil?
    /// Pourquoi la dernière connexion a raté.
    public private(set) var echec: String?
    public private(set) var media: Media?
    public private(set) var phase = Phase.repos
    public private(set) var panne: Panne?
    public private(set) var joue = false
    public private(set) var position = 0.0
    public private(set) var duree = 0.0
    public private(set) var volume = 0.0
    public private(set) var vitesse = 1.0
    public private(set) var audio: [Piste] = []
    public private(set) var sousTitres: [Piste] = []

    @ObservationIgnored private let dehors: Dehors
    @ObservationIgnored private var attendu: Media?
    @ObservationIgnored private var patience: Task<Void, Never>?
    @ObservationIgnored private var liste: [EssaiTele] = []
    @ObservationIgnored private var rang = 0
    /// Change à chaque vidéo envoyée : une réponse en retard ne compte plus.
    @ObservationIgnored private var tour = 0
    @ObservationIgnored private var note = Date.distantPast
    @ObservationIgnored private var vivant = Date.distantPast
    @ObservationIgnored private var envoi = Date.distantPast
    @ObservationIgnored private var cible: (position: Double, jusque: Date)?
    @ObservationIgnored private var mise = MiseEnLangue()

    public init(_ dehors: Dehors) { self.dehors = dehors }

    public var enDirect: Bool { media?.genre == .direct }

    // MARK: Ordres

    /// Relie l’iPhone à cette télé, puis y lance la vidéo.
    public func connecter(_ a: Appareil, _ m: Media? = nil) {
        if connexion == .faite, appareil?.id == a.id {
            if let m { envoyer(m) }
            return
        }
        noter()
        sansTele()
        (attendu, connexion, appareil) = (m, .enCours, a)
        patience?.cancel()
        patience = Task { [weak self, dehors] in
            guard (try? await dehors.dormir(25)) != nil, !Task.isCancelled else { return }
            self?.rater()
        }
        Task {
            do { try await dehors.lien.connecter(a.id) } catch { if connexion == .enCours, appareil?.id == a.id { rater() } }
        }
    }

    public func envoyer(_ m: Media) {
        noter()
        let v = m.memeOeuvre(media) ? vitesse : 1
        sansVideo()
        liste = dehors.essais(m)
        (rang, note) = (0, dehors.maintenant())
        (media, vitesse, position) = (m, v, m.depart)
        charger()
    }

    public func reessayer() {
        rang = 0
        charger()
    }

    public func passerAuSuivant() { if let m = media.flatMap(dehors.suivant) { envoyer(m) } }

    /// Rend la main à l’iPhone, avec de quoi continuer au même endroit.
    @discardableResult public func quitter() -> Media? {
        var m = media
        m?.depart = phase == .fin || enDirect ? 0 : position
        noter()
        patience?.cancel()
        attendu = nil
        dehors.lien.quitter()
        sansTele()
        return m
    }

    public func basculer() {
        if phase == .panne || phase == .fin {
            if phase == .fin { position = 0 }
            return reessayer()
        }
        joue.toggle()
        if joue { return dehors.lien.lire() }
        noter()
        dehors.lien.pause()
    }

    public func aller(_ secondes: Double) {
        guard media != nil, !enDirect else { return }
        let p = max(0, min(duree > 0 ? duree : .infinity, secondes))
        // La télé n’a plus rien en mémoire : il faut lui renvoyer la vidéo.
        if phase == .fin {
            if p >= duree { return }
            position = p
            return reessayer()
        }
        cible = (p, dehors.maintenant().addingTimeInterval(4))
        position = p
        dehors.lien.aller(p)
    }

    public func sauter(_ secondes: Double) { aller(position + secondes) }

    public func regler(volume v: Double) {
        volume = v
        dehors.lien.volume(v)
    }

    public func choisirAudio(_ id: String) {
        mise.audioChoisi = true
        activer(audio: id)
        guard let media, let p = audio.first(where: \.active) else { return }
        var l = dehors.choisies(media)
        (l.audio, l.nomAudio) = (p.langue, p.nom)
        dehors.retenir(media, l)
        mettreLangues()
    }

    public func choisirSousTitre(_ id: String?) {
        mise.textesChoisis = true
        activer(textes: .some(id))
        guard let media else { return }
        let p = sousTitres.first(where: \.active)
        var l = dehors.choisies(media)
        (l.textes, l.nomTextes) = (p.map { .langue($0.langue) } ?? .sans, p?.nom)
        dehors.retenir(media, l)
    }

    public func choisirVitesse(_ v: Double) {
        guard media != nil, !enDirect else { return }
        let (avant, celle) = (vitesse, tour)
        vitesse = v
        Task {
            // Certaines télés ne savent pas changer de vitesse : on montre ce qui se passe vraiment.
            do { try await dehors.lien.vitesse(v) } catch { if tour == celle, vitesse == v { vitesse = avant } }
        }
    }

    /// La même vidéo dans une autre version, au même endroit.
    public func changerVersion(_ v: Version) {
        guard var m = media else { return }
        (m.choisie, m.depart) = (v, position)
        envoyer(m)
    }

    // MARK: Ce que dit la télé

    public func signaler(_ s: SignalTele) {
        switch s {
        case let .connecte(a, v):
            patience?.cancel()
            let m = attendu
            (attendu, connexion, appareil, echec, volume) = (nil, .faite, a, nil, v)
            if let m { envoyer(m) }
            return
        case .deconnecte:
            if connexion == .aucune { return }
            if connexion == .enCours { return rater() }
            noter()
            return sansTele()
        case let .volume(v): return volume = v
        case let .media(cle):
            if media != nil || attendu != nil { return }
            Task {
                guard let m = await dehors.retrouver(cle), media == nil, connexion == .faite else { return }
                (liste, rang, media) = (dehors.essais(m), 0, m)
            }
            return
        default: break
        }
        guard media != nil else { return }
        switch s {
        case .charge, .joue, .pause:
            vivant = dehors.maintenant()
            if phase == .panne { return }
            if case .charge = s { return phase = .chargement }
            phase = .lecture
            if case .joue = s { joue = true } else { joue = false }
        case let .temps(p, d):
            let t = dehors.maintenant()
            vivant = t
            if let cible, t < cible.jusque, abs(p - cible.position) > 3 { return }
            cible = nil
            position = p
            duree = enDirect ? 0 : d > 0 ? d : duree
            if t.timeIntervalSince(note) >= 5 { noter() }
        case let .pistes(a, t):
            (audio, sousTitres) = (a, t)
            mettreLangues()
        case .fin:
            // Un direct qui s’arrête a été coupé par le serveur.
            if enDirect { return signaler(.erreur) }
            (phase, joue, position) = (.fin, false, duree)
            noter()
            // En rouvrant l’appli longtemps après la fin, personne n’attend plus la suite.
            if dehors.maintenant().timeIntervalSince(vivant) < 15 { passerAuSuivant() }
        case .erreur:
            // La télé répète parfois l’échec de la version précédente.
            if dehors.maintenant().timeIntervalSince(envoi) > 1.5 { echouer() }
        default: break
        }
    }

    // MARK: Dedans

    private func sansVideo() {
        (media, panne, phase, joue, position, duree) = (nil, nil, .repos, false, 0, 0)
        (vitesse, audio, sousTitres, cible) = (1, [], [], nil)
        tour += 1
    }
    private func sansTele() {
        sansVideo()
        (connexion, appareil, echec, volume) = (.aucune, nil, nil, 0)
    }

    private func noter() {
        note = dehors.maintenant()
        if let media, !enDirect, duree > 0 { dehors.noter(media, position, duree) }
    }

    private func rater() {
        patience?.cancel()
        attendu = nil
        let nom = appareil?.nom ?? "La télé"
        sansTele()
        echec = "\(nom) ne répond pas"
    }

    private func charger() {
        guard let media else { return }
        tour += 1
        guard rang < liste.count else {
            (phase, joue, panne) = (.panne, false, direPanneTele(media.genre, lisible: !liste.isEmpty))
            return
        }
        envoi = dehors.maintenant()
        // La télé peut encore donner la position de la vidéo d’avant.
        cible = (position, envoi.addingTimeInterval(8))
        (phase, panne, joue, audio, sousTitres, mise) = (.chargement, nil, true, [], [], MiseEnLangue())
        let v = VideoTele(essai: liste[rang], cle: media.cle, direct: enDirect, depart: enDirect ? 0 : position, vitesse: vitesse, titre: media.titre, sousTitre: media.sousTitre, image: media.image)
        let celle = tour
        Task {
            do { try await dehors.lien.charger(v) } catch { if tour == celle { echouer() } }
        }
    }

    private func echouer() {
        rang += 1
        charger()
    }

    private func mettreLangues() {
        guard let media else { return }
        let r = mise.regler(audio: audio, sousTitres: sousTitres, voulues: dehors.langues(), choisies: dehors.choisies(media))
        if r.audio != nil || r.textes != nil { activer(audio: r.audio, textes: r.textes) }
    }

    /// La télé attend d’un coup toutes les pistes à passer. `textes` à l’intérieur de `nil` : sans sous-titres.
    private func activer(audio a: String? = nil, textes t: String?? = nil) {
        if let a { for i in audio.indices { audio[i].active = audio[i].id == a } }
        if let t { for i in sousTitres.indices { sousTitres[i].active = sousTitres[i].id == t } }
        dehors.lien.pistes((audio + sousTitres).filter(\.active).map(\.id))
    }
}
