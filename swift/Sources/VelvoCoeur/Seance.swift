import Foundation
import Observation

public struct Media: Sendable, Equatable {
    /// « direct:ID », « film:ID », « serie:ID:S:E »
    public var cle: String
    public var genre: GenreVideo
    public var titre: String
    public var sousTitre: String?
    public var image: String?
    public var versions: [Version]
    /// Version choisie à la main.
    public var choisie: Version?
    /// Adresse déjà connue, pour un programme à revoir.
    public var adresse: String?
    /// Où reprendre, en secondes.
    public var depart: Double = 0
    /// Ce qu’il faut noter pour reprendre plus tard, et l’épisode d’après.
    public var repere: Repere?
    public var suivant: Repere?

    public init(cle: String, genre: GenreVideo, titre: String, sousTitre: String? = nil, image: String? = nil, versions: [Version] = [], choisie: Version? = nil, adresse: String? = nil, depart: Double = 0, repere: Repere? = nil, suivant: Repere? = nil) {
        (self.cle, self.genre, self.titre, self.sousTitre, self.image, self.versions) = (cle, genre, titre, sousTitre, image, versions)
        (self.choisie, self.adresse, self.depart, self.repere, self.suivant) = (choisie, adresse, depart, repere, suivant)
    }

    /// La même vidéo, dans la même version : rien à relancer.
    public func memeLecture(_ b: Media?) -> Bool { cle == b?.cle && choisie?.signature == b?.choisie?.signature }
    /// Ce à quoi tient un choix fait à la main : la chaîne, le film, ou toute la série.
    public var cleOeuvre: String { repere.map { $0.genre == .film ? $0.cle : "serie:\($0.id)" } ?? cle }
    /// Le même film, ou deux épisodes de la même série.
    public func memeOeuvre(_ b: Media?) -> Bool { genre == b?.genre && genre != .direct && (cle == b?.cle || (repere != nil && repere?.id == b?.repere?.id)) }
}

public struct Piste: Sendable, Equatable, Identifiable {
    public var id: String
    public var nom: String
    public var langue: String
    public var active: Bool
    public init(id: String, nom: String, langue: String, active: Bool) { (self.id, self.nom, self.langue, self.active) = (id, nom, langue, active) }
}

/// Un lecteur vidéo, vu de la séance.
@MainActor public protocol Pilote: AnyObject {
    func charger(_ essai: Essai, depart: Double)
    func lire()
    func pause()
    func aller(_ secondes: Double)
    func audio(_ id: String)
    func sousTitre(_ id: String?)
    func muet(_ oui: Bool)
    func vitesse(_ v: Double)
    /// Définition à ne pas dépasser ; `nil` : le lecteur choisit selon le réseau.
    func image(_ max: CGSize?)
    func vider()
}

public enum Signal: Sendable {
    case pret, attente, fin, erreur
    case temps(position: Double, charge: Double, duree: Double)
    case joue(Bool)
    case pistes(audio: [Piste], sousTitres: [Piste])
    case images([CGSize], actuelle: CGSize?)
    case tele(Bool)
    /// Le son passe, mais ce lecteur ne sait pas montrer l’image.
    case sansImage
}

public enum Phase: Sendable { case repos, chargement, lecture, fin, panne }

/// Une lecture, de l’ouverture à la fin : essais successifs, relances, reprise, langues.
/// Ne connaît aucun lecteur vidéo : elle donne des ordres à un pilote, qui lui renvoie des signaux.
@MainActor @Observable public final class Seance {
    public struct Dehors {
        public var pilote: (Moteur) -> any Pilote
        public var essais: (Media) -> [Essai]
        /// Ce que le serveur répond pour cette adresse ; 0 s’il se tait.
        public var sonder: @MainActor (Essai) async -> Int
        public var noter: (Media, Double, Double) -> Void
        /// L’image tient depuis quelques secondes avec cet essai ; les autres, avant lui, n’avaient rien donné.
        public var montrer: (Media, Essai, [Echec]) -> Void
        /// Les langues voulues pour toutes les vidéos.
        public var langues: () -> Langues
        /// Celles que l’on a choisies à la main pour cette chaîne, ce film ou cette série, et de quoi les garder.
        public var choisies: (Media) -> Langues
        public var retenir: (Media, Langues) -> Void
        public var maintenant: () -> Date
        public var dormir: (Double) async throws -> Void
        /// Combien de fois plus longtemps attendre avant de croire une vidéo en panne.
        public var patience: Double

        public init(pilote: @escaping (Moteur) -> any Pilote, essais: @escaping (Media) -> [Essai], sonder: @escaping @MainActor (Essai) async -> Int, noter: @escaping (Media, Double, Double) -> Void, montrer: @escaping (Media, Essai, [Echec]) -> Void = { _, _, _ in }, langues: @escaping () -> Langues, choisies: @escaping (Media) -> Langues, retenir: @escaping (Media, Langues) -> Void, maintenant: @escaping () -> Date = { Date() }, dormir: @escaping (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }, patience: Double = 1) {
            (self.pilote, self.essais, self.sonder, self.noter, self.montrer) = (pilote, essais, sonder, noter, montrer)
            (self.langues, self.choisies, self.retenir) = (langues, choisies, retenir)
            (self.maintenant, self.dormir, self.patience) = (maintenant, dormir, patience)
        }
    }

    public private(set) var media: Media?
    public private(set) var essai: Essai?
    public private(set) var phase = Phase.repos
    public private(set) var panne: Panne?
    /// Ce que veut l’utilisateur ; l’image peut encore se charger.
    public private(set) var joue = false
    public private(set) var position = 0.0
    public private(set) var duree = 0.0
    /// Position jusqu’où la vidéo est déjà téléchargée.
    public private(set) var charge = 0.0
    public private(set) var muet = false
    public private(set) var audio: [Piste] = []
    public private(set) var sousTitres: [Piste] = []
    /// L’image est sur une télé, par AirPlay.
    public private(set) var surTele = false
    public private(set) var vitesse = 1.0
    /// Définitions proposées par la vidéo, de la plus grande à la plus petite ; vide s’il n’y en a qu’une.
    public private(set) var images: [CGSize] = []
    public private(set) var imageMax: CGSize?
    public private(set) var image: CGSize?

    @ObservationIgnored private let dehors: Dehors
    @ObservationIgnored private var liste: [Essai] = []
    @ObservationIgnored private var rang = 0
    @ObservationIgnored private var reprises = 0
    /// Les essais déjà passés, qui n’ont rien donné.
    @ObservationIgnored private var echecs: [Echec] = []
    /// Cet essai a déjà montré de l’image.
    @ObservationIgnored private var aLu = false
    /// Et elle tient : ce n’était pas un faux départ.
    @ObservationIgnored private var tient = false
    /// Où cet essai a commencé.
    @ObservationIgnored private var debut = 0.0
    /// Une panne est en cours de traitement : les signaux ne comptent plus.
    @ObservationIgnored private var sourd = true
    @ObservationIgnored private var ouverture = 0
    @ObservationIgnored private var relance: Task<Void, Never>?
    @ObservationIgnored private var garde: Task<Void, Never>?
    @ObservationIgnored private var mouvement = Date.distantPast
    @ObservationIgnored private var lanceLe = Date.distantPast
    @ObservationIgnored private var depuis: Date?
    @ObservationIgnored private var note = Date.distantPast
    @ObservationIgnored private var cible: (position: Double, jusque: Date)?
    @ObservationIgnored private var mise = MiseEnLangue()
    /// Un appel l’a mise en pause : elle repartira d’elle-même après.
    @ObservationIgnored private var coupee = false
    /// Le début de la pause.
    @ObservationIgnored private var arret = Date.distantPast
    /// Elle s’est arrêtée pendant une pause : rien ne repart avant qu’on le demande.
    @ObservationIgnored private var aRelancer = false
    /// Un refus du serveur a déjà eu son second tour.
    @ObservationIgnored private var insiste = false

    public init(_ dehors: Dehors) { self.dehors = dehors }

    private var pilote: (any Pilote)? { essai.map { dehors.pilote($0.moteur) } }
    public var enDirect: Bool { media?.genre == .direct }

    // MARK: Ordres

    public func ouvrir(_ m: Media, muet: Bool = false) {
        noter()
        arreter()
        ouverture += 1
        // La vitesse choisie vaut pour toute la série, pas pour le film d’après.
        if !m.memeOeuvre(media) { vitesse = 1 }
        liste = dehors.essais(m)
        (rang, reprises, aLu, echecs, coupee, insiste) = (0, 0, false, [], false, false)
        note = dehors.maintenant()
        (media, self.muet, joue, position, duree, charge, imageMax) = (m, muet, true, m.depart, 0, 0, nil)
        lancer()
    }

    public func fermer() {
        guard media != nil else { return }
        noter()
        arreter()
        ouverture += 1
        pilote?.vider()
        (aLu, coupee) = (false, false)
        (media, essai, panne, phase, joue, position, duree, charge) = (nil, nil, nil, .repos, false, 0, 0, 0)
        (audio, sousTitres, images, image, imageMax, surTele, vitesse) = ([], [], [], nil, nil, false, 1)
    }

    public func basculer() {
        coupee = false
        if phase == .panne { return reessayer() }
        if phase == .fin {
            (joue, position) = (true, 0)
            return lancer()
        }
        joue.toggle()
        if joue {
            // Un direct n’attend pas : au bout d’une demi-minute, le serveur n’a souvent plus la suite.
            if aRelancer || (enDirect && dehors.maintenant().timeIntervalSince(arret) > 30) { lancer() } else { pilote?.lire() }
        } else {
            arret = dehors.maintenant()
            pilote?.pause()
            noter()
        }
    }

    /// Un appel, une alarme : la vidéo s’arrête.
    public func interrompre() {
        guard joue else { return }
        basculer()
        coupee = true
    }

    /// `reprendre` : l’iPhone propose de repartir. Une pause voulue, elle, reste une pause.
    public func finInterruption(reprendre: Bool) {
        guard coupee else { return }
        coupee = false
        if !reprendre || joue { return }
        if enDirect, phase != .panne { versDirect() } else { basculer() }
    }

    public func reessayer() {
        guard media != nil else { return }
        (rang, reprises, aLu, joue, echecs, insiste) = (0, 0, false, true, [], false)
        lancer()
    }

    /// Reprend le direct là où il en est vraiment.
    public func versDirect() {
        guard enDirect else { return }
        joue = true
        lancer()
    }

    public func aller(_ secondes: Double) {
        guard media != nil, !enDirect else { return }
        position = max(0, min(duree > 0 ? duree : .infinity, secondes))
        cible = (position, dehors.maintenant().addingTimeInterval(1.5))
        mouvement = dehors.maintenant()
        if phase != .fin { return pilote?.aller(position) ?? () }
        joue = true
        lancer()
    }

    public func sauter(_ secondes: Double) { aller(position + secondes) }

    public func couperSon(_ oui: Bool) {
        muet = oui
        pilote?.muet(oui)
    }

    /// À la main : cela vaut pour cette chaîne, ce film ou cette série, jusqu’à ce que l’on en change.
    public func choisirAudio(_ id: String) {
        mise.audioChoisi = true
        pilote?.audio(id)
        for i in audio.indices { audio[i].active = audio[i].id == id }
        guard let media, let p = audio.first(where: \.active) else { return }
        var l = dehors.choisies(media)
        (l.audio, l.nomAudio) = (p.langue, p.nom)
        dehors.retenir(media, l)
        // Une autre voix peut demander des sous-titres, ou s’en passer.
        mettreLangues()
    }

    public func choisirSousTitre(_ id: String?) {
        mise.textesChoisis = true
        pilote?.sousTitre(id)
        for i in sousTitres.indices { sousTitres[i].active = sousTitres[i].id == id }
        guard let media else { return }
        let p = sousTitres.first(where: \.active)
        var l = dehors.choisies(media)
        (l.textes, l.nomTextes) = (p.map { .langue($0.langue) } ?? .sans, p?.nom)
        dehors.retenir(media, l)
    }

    /// Les langues voulues ont changé : la vidéo en cours les prend aussitôt.
    public func revoirLangues() {
        mise = MiseEnLangue()
        mettreLangues()
    }

    public func choisirVitesse(_ v: Double) {
        guard media != nil, !enDirect else { return }
        vitesse = v
        pilote?.vitesse(v)
    }

    public func choisirImage(_ max: CGSize?) {
        imageMax = max
        pilote?.image(max)
    }

    /// Les lecteurs qui peuvent essayer cette vidéo, dans cette version.
    public var lecteurs: [Moteur] { [Moteur.apple, .vlc].filter { m in liste.contains { $0.moteur == m && $0.version == essai?.version } } }

    /// La même vidéo au même endroit, avec l’autre lecteur : l’un rend parfois ce que l’autre rate.
    public func choisirLecteur(_ m: Moteur) {
        guard let e = essai, e.moteur != m, let i = liste.firstIndex(where: { $0.moteur == m && $0.version == e.version }) else { return }
        noter()
        arreter()
        (rang, reprises, aLu, joue, echecs) = (i, 0, false, true, [Echec(e, sansImage: true, voulu: true)])
        lancer()
    }

    /// La même vidéo dans une autre version, au même endroit.
    public func changerVersion(_ v: Version) {
        guard var m = media else { return }
        (m.choisie, m.depart) = (v, position)
        ouvrir(m, muet: muet)
    }

    /// Enregistre la position : à appeler quand l’appli passe en arrière-plan.
    public func noter() {
        note = dehors.maintenant()
        if let media, aLu, duree > 0 { dehors.noter(media, position, duree) }
    }

    // MARK: Signaux du pilote

    public func signaler(_ s: Signal) {
        if case let .tele(oui) = s { return surTele = oui }
        guard media != nil, !sourd else { return }
        switch s {
        case .pret: phase = .lecture
        case .attente: phase = .chargement
        case let .temps(p, c, d): avancer(p, c, d)
        case let .joue(oui):
            if oui == joue { return }
            joue = oui
            if !oui {
                arret = dehors.maintenant()
                noter()
            }
        case let .pistes(a, t):
            (audio, sousTitres) = (a, t)
            mettreLangues()
        case let .images(l, actuelle): (images, image) = (l, actuelle)
        case .fin:
            if enDirect { return echouer() } // un direct n’a pas de fin : le serveur a coupé
            position = duree
            noter()
            arreter()
            (phase, joue) = (.fin, false)
        case .erreur: echouer()
        case .sansImage: laisserLaPlace()
        case .tele: break
        }
    }

    // MARK: Dedans

    private func arreter() {
        relance?.cancel()
        garde?.cancel()
        sourd = true
    }

    /// Sans aucun mouvement pendant ce temps, la vidéo est considérée comme en panne.
    private func surveiller() {
        garde?.cancel()
        mouvement = dehors.maintenant()
        garde = Task { [weak self, dehors] in
            var dernier = dehors.maintenant()
            while !Task.isCancelled {
                guard (try? await dehors.dormir(1)) != nil, let self, !Task.isCancelled else { return }
                let t = dehors.maintenant()
                // Après une veille de l’iPhone, l’absence de mouvement ne veut rien dire.
                if t.timeIntervalSince(dernier) > 5 || !self.joue { self.mouvement = t }
                dernier = t
                if t.timeIntervalSince(self.mouvement) > (self.enDirect ? 15 : 30) * dehors.patience { return self.echouer(lent: true) }
            }
        }
    }

    private func lancer() {
        guard rang < liste.count else { return renoncer() }
        let e = liste[rang]
        if let ancien = essai, ancien.moteur != e.moteur { dehors.pilote(ancien.moteur).vider() }
        relance?.cancel()
        (depuis, cible, mise, sourd, tient, debut, aRelancer) = (nil, nil, MiseEnLangue(), false, false, position, false)
        (essai, phase, panne, audio, sousTitres, images, image) = (e, .chargement, nil, [], [], [], nil)
        let p = dehors.pilote(e.moteur)
        p.muet(muet)
        p.vitesse(vitesse)
        p.image(imageMax)
        p.charger(e, depart: enDirect ? 0 : position)
        lanceLe = dehors.maintenant()
        surveiller()
    }

    /// Un flux qui marchait revient souvent de lui-même : on le relance, de moins en moins vite. Sinon, essai suivant.
    private func echouer(lent: Bool = false) {
        arreter()
        var attente = 0.0
        if aLu, reprises < (enDirect ? 5 : 2) {
            attente = 0.5 * pow(2, Double(reprises))
            reprises += 1
        } else {
            if let essai { echecs.append(Echec(essai, lent: lent)) }
            (rang, reprises, aLu) = (rang + 1, 0, false)
            if rang >= liste.count { return renoncer() }
        }
        phase = .chargement
        relance = Task { [weak self, dehors] in
            if attente > 0, (try? await dehors.dormir(attente)) == nil { return }
            guard let self, !Task.isCancelled else { return }
            if joue { lancer() } else { aRelancer = true }
        }
    }

    /// Le son passe sans l’image : le lecteur suivant saura peut-être la montrer. S’il n’y en a pas, c’est sans doute une radio, et on l’écoute.
    private func laisserLaPlace() {
        guard let essai, liste.indices.contains(rang + 1), liste[rang + 1].version == essai.version else { return }
        arreter()
        echecs.append(Echec(essai, sansImage: true))
        (rang, reprises, aLu, position) = (rang + 1, 0, false, debut)
        lancer()
    }

    private func renoncer() {
        guard let media else { return }
        arreter()
        pilote?.vider()
        (essai, phase) = (nil, .chargement)
        let celle = ouverture
        Task {
            let code = if let premier = liste.first { await dehors.sonder(premier) } else { Int?.none }
            guard celle == ouverture, sourd else { return }
            // Beaucoup d’abonnements n’ouvrent qu’une lecture à la fois, et le serveur met quelques secondes à oublier la précédente.
            if let code, estUnRefus(code), !insiste {
                insiste = true
                guard (try? await dehors.dormir(4)) != nil, celle == ouverture, sourd else { return }
                if joue {
                    rang = 0
                    return lancer()
                }
            }
            (phase, panne, joue) = (.panne, direPanne(media.genre, code: code), false)
        }
    }

    private func mettreLangues() {
        guard let media else { return }
        let r = mise.regler(audio: audio, sousTitres: sousTitres, voulues: dehors.langues(), choisies: dehors.choisies(media))
        if let id = r.audio { pilote?.audio(id) }
        if let id = r.textes { pilote?.sousTitre(id) }
    }

    private func avancer(_ p: Double, _ c: Double, _ d: Double) {
        let t = dehors.maintenant()
        // Juste après un saut, le lecteur donne encore l’ancienne position.
        if let cible, t < cible.jusque, abs(p - cible.position) > 3 { return }
        cible = nil
        if abs(p - position) > 0.05 {
            mouvement = t
            aLu = true
            let premiere = depuis ?? t
            depuis = premiere
            if t.timeIntervalSince(premiere) > 10 { reprises = 0 }
            if !tient, t.timeIntervalSince(premiere) > 5, let media, let essai {
                (tient, insiste) = (true, false)
                // Un lecteur qui a trop tardé n’est en cause que si le suivant, lui, est parti vite : sinon, c’est le réseau.
                dehors.montrer(media, essai, premiere.timeIntervalSince(lanceLe) < 8 ? echecs : echecs.filter { !$0.lent })
            }
            if joue, phase == .chargement { phase = .lecture }
        }
        (position, charge) = (p, c)
        if d > 0, d.isFinite, !enDirect, d != duree { duree = d }
        if t.timeIntervalSince(note) >= 5 { noter() }
    }
}
