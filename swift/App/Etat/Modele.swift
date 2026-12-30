import SwiftUI
import VelvoCoeur

struct SuiviSource: Equatable {
    var charge = false
    var avancee: Avancee?
    var erreur: String?
}

/// Ce que l’accueil met en avant, choisi dans le pays de l’utilisateur.
nonisolated struct Vitrine: Sendable {
    var une: [Une] = []
    var films: [Oeuvre] = []
    var series: [Oeuvre] = []

    init() {}
    init(_ e: Etalage, films f: RayonVu?, series s: RayonVu?, annee: Int) {
        // Quelques centaines suffisent : elles arrivent déjà de la plus récente à la plus ancienne.
        let recents = f.map { e.oeuvres(.films, $0, limite: 600) } ?? [], suites = s.map { e.oeuvres(.series, $0, limite: 600) } ?? []
        une = aLaUne(films: recents, series: suites, annee: annee)
        films = Array(recents.lazy.filter { !$0.adulte && $0.affiche != nil }.prefix(24))
        series = Array(suites.lazy.filter { !$0.adulte && $0.affiche != nil }.prefix(24))
    }
}

/// Tout ce que montre l’appli.
@Observable final class Modele {
    let prefs = Preferences()
    let traductions = Traductions()
    @ObservationIgnored private(set) lazy var guide = LeGuide(self)
    @ObservationIgnored private(set) lazy var fiches = LesFiches(self)
    @ObservationIgnored private(set) lazy var lecture = Lecture(self)
    @ObservationIgnored private(set) lazy var suivis = LesSuivis(self)
    @ObservationIgnored private(set) lazy var rappels = LesRappels(self)
    @ObservationIgnored private(set) lazy var telechargements = Telechargements(self)
    @ObservationIgnored private(set) lazy var chercheur = ChercheurDeCategories()

    private(set) var sources: [Source] = []
    private(set) var parSource: [String: Catalogue] = [:]
    private(set) var suivi: [String: SuiviSource] = [:]
    /// Le catalogue de la source choisie, sans ce que l’on a masqué, prêt à montrer.
    private(set) var etalage = Etalage()
    /// Change avec lui.
    private(set) var edition = 0
    private(set) var vitrine = Vitrine()
    /// Le pays ouvert d’office, pour chaque genre.
    private(set) var maisons: [Genre: RayonVu] = [:]
    /// Catégories masquées, pour pouvoir les rendre.
    private(set) var masquees: [Categorie] = []
    /// Tous les préfixes du fournisseur, gardés ou non, pour pouvoir choisir.
    private(set) var prefixes: [Genre: [Prefixe]] = [:]
    /// Les catalogues enregistrés ont été relus.
    private(set) var ouvert = false
    /// L’heure, qui avance toute seule à l’écran.
    private(set) var maintenant = Date()
    @ObservationIgnored private var travaux: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var calcul = 0
    @ObservationIgnored private var refonte: Task<Void, Never>?

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["VELVO_REMISE"] == "1" { remettreAZero() }
        #endif
        // iOS n’annonce le rappel touché au lancement que si son destinataire est déjà là.
        _ = rappels
        sources = Coffre.lire("sources").flatMap { try? JSONDecoder().decode([Source].self, from: $0) } ?? []
        Task {
            while true {
                try? await Task.sleep(for: .seconds(20))
                maintenant = Date()
            }
        }
        Task { await ouvrir() }
    }

    #if DEBUG
    /// Pour les essais : une appli neuve.
    private func remettreAZero() {
        for n in ["sources", "tmdb"] { Coffre.ecrire(n, nil) }
        for f in (try? FileManager.default.contentsOfDirectory(at: Fichiers.dossier, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: f) }
        prefs.oublierTout()
    }
    #endif

    // MARK: Sources

    private func garderSources() { Coffre.ecrire("sources", try? JSONEncoder().encode(sources)) }
    private func dossier(_ id: String) -> URL { Fichiers.dossier.appending(path: "catalogue-\(id)", directoryHint: .isDirectory) }

    func nomLibre() -> String {
        if sources.isEmpty { return "Maison" }
        var n = sources.count + 1
        while sources.contains(where: { $0.nom == "Source \(n)" }) { n += 1 }
        return "Source \(n)"
    }

    /// Vérifie l’accès, puis ajoute la source.
    func ajouter(_ acces: Acces) async throws -> Source {
        let (a, compte) = try await verifier(acces)
        if let deja = sources.first(where: { $0.acces == a }) { return deja }
        let s = Source(id: UUID().uuidString.lowercased(), nom: nomLibre(), acces: a, fin: compte?.fin, connexions: compte?.connexions, hls: compte?.hls)
        sources.append(s)
        garderSources()
        return s
    }

    func nomSource(_ id: String) -> String? { sources.first { $0.id == id }?.nom }
    /// Des titres du même genre que celui-ci ou, quand on l’ignore, de la même catégorie.
    func voisins(_ u: Une, _ f: FicheComplete) async -> (memeGenre: Bool, titres: [Oeuvre]) {
        let e = etalage, genres = f.fiche.genres ?? []
        return await Task.detached { proches(de: u.oeuvre, dans: e.oeuvres(u.genre), categories: e.catalogue.categories.filter { $0.genre == u.genre }, genres: genres) }.value
    }

    func renommer(_ id: String, _ nom: String) {
        guard let i = sources.firstIndex(where: { $0.id == id }), !nom.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        sources[i].nom = nom
        garderSources()
    }

    func retirer(_ id: String) {
        travaux[id]?.cancel()
        travaux[id] = nil
        if case let .fichier(garde, _, _) = sources.first(where: { $0.id == id })?.acces { try? FileManager.default.removeItem(at: URL.documentsDirectory.appending(path: garde)) }
        sources.removeAll { $0.id == id }
        garderSources()
        (parSource[id], suivi[id]) = (nil, nil)
        try? FileManager.default.removeItem(at: dossier(id))
        Fichiers.effacer("guide-\(id).json")
        if prefs.source == id { prefs.source = nil }
        refaire()
    }

    // MARK: Chargement

    private func ouvrir() async {
        for s in sources {
            let d = dossier(s.id)
            if let c = await Task.detached(priority: .userInitiated, operation: { relire(d) }).value { parSource[s.id] = c }
        }
        await recalculer()
        ouvert = true
        rafraichir()
        // Ce qui se téléchargeait repart.
        _ = telechargements.file
    }

    /// Actualise ce qui manque, est ancien ou incomplet, sans attendre pour afficher l’ancien.
    func rafraichir() {
        maintenant = Date()
        guard ouvert else { return }
        for s in sources {
            let c = parSource[s.id]
            if c == nil || Date().timeIntervalSince(c!.date) > (c!.manques.isEmpty ? 12 * 3600 : 600) { actualiser(s) }
        }
        suivis.relire()
        rappels.ranger()
    }

    @discardableResult func actualiser(_ s: Source) -> Task<Void, Never> {
        if let t = travaux[s.id] { return t }
        suivi[s.id] = SuiviSource(charge: true)
        let t = Task {
            defer { travaux[s.id] = nil }
            do {
                let recu = try await chargerSource(s) { a in Task { @MainActor in if self.suivi[s.id]?.charge == true { self.suivi[s.id]?.avancee = a } } }
                guard sources.contains(where: { $0.id == s.id }) else { return }
                let c = completer(recu, avec: parSource[s.id])
                parSource[s.id] = c
                await recalculer()
                suivi[s.id] = SuiviSource()
                let d = dossier(s.id)
                Task.detached(priority: .utility) { try? garder(c, dans: d) }
                Task { await relireLeCompte(s) }
            } catch {
                if !Task.isCancelled { suivi[s.id] = SuiviSource(erreur: error.localizedDescription) }
            }
        }
        travaux[s.id] = t
        return t
    }

    /// La date de fin et le nombre d’écrans ont pu changer depuis la dernière fois.
    private func relireLeCompte(_ s: Source) async {
        guard let client = ClientXtream(s.acces), let compte = try? await client.connecter(), let i = sources.firstIndex(where: { $0.id == s.id }) else { return }
        (sources[i].fin, sources[i].connexions, sources[i].hls) = (compte.fin, compte.connexions, compte.hls)
        garderSources()
    }

    /// Un réglage a changé : le catalogue affiché est à refaire. Plusieurs changements de suite ne le refont qu’une fois.
    func refaire(apres attente: Duration = .zero) {
        refonte?.cancel()
        refonte = Task {
            try? await Task.sleep(for: attente)
            if !Task.isCancelled { await recalculer() }
        }
    }

    private func recalculer() async {
        calcul += 1
        let celui = calcul
        let voulus = sources.filter { prefs.source == nil || $0.id == prefs.source }.compactMap { parSource[$0.id] }
        let (cachees, ecartes, siens, ici) = (prefs.masquees, prefs.ecartes, misDeCote, Locale.current)
        let r = await Task.detached(priority: .userInitiated) { () -> (Etalage, [Categorie], [Genre: [Prefixe]]) in
            let reuni = voulus.count == 1 ? voulus[0] : fusionner(voulus)
            var prefixes: [Genre: [Prefixe]] = [:]
            for g in Genre.allCases { prefixes[g] = reuni.prefixes(g, region: ici.region?.identifier, langue: ici.language.languageCode?.identifier) }
            return (Etalage(reuni.filtre(ecartes: ecartes, masquees: cachees, toujours: siens)), reuni.categories.filter { !$0.adulte && cachees.contains($0.id) }, prefixes)
        }.value
        guard celui == calcul else { return }
        (etalage, masquees, prefixes) = r
        edition = celui
        await choisirMaisons()
        guide.suivreCatalogue()
        suivis.relire()
    }

    /// Chaînes aimées, Ma liste, ce que l’on a commencé : tout cela reste, même venu d’un groupe que l’on ne garde pas.
    private var misDeCote: Set<String> {
        var l = Set(prefs.chainesFavorites)
        for cle in prefs.maListe { l.insert(String(cle.drop { $0 != ":" }.dropFirst())) }
        for a in prefs.avancements.values { l.insert(a.repere.id) }
        return l
    }

    // MARK: Choisir ses préfixes

    /// Les genres que le fournisseur range par préfixe.
    var genresAChoisir: [Genre] { Genre.allCases.filter { (prefixes[$0]?.count ?? 0) > 1 } }
    /// On n’en garde qu’une partie, quelque part.
    var partiel: Bool { Genre.allCases.contains { !gardes($0).isEmpty } }

    /// Ceux que l’on garde dans ce genre ; vide : tous sont montrés.
    func gardes(_ g: Genre) -> Set<String> {
        let tous = Set((prefixes[g] ?? []).map(\.id)), l = tous.subtracting(prefs.ecartes[g] ?? [])
        return l.count == tous.count ? [] : l
    }

    /// Le premier que l’on garde écarte tous les autres ; le dernier que l’on retire les ramène tous.
    func basculer(_ p: Prefixe, _ g: Genre) {
        var l = gardes(g)
        if l.remove(p.id) == nil { l.insert(p.id) }
        prefs.ecartes[g] = l.isEmpty ? nil : Set((prefixes[g] ?? []).map(\.id)).subtracting(l)
        refaire(apres: .milliseconds(500))
    }

    func toutMontrer(_ g: Genre) {
        prefs.ecartes[g] = nil
        refaire()
    }

    /// Le pays ouvert d’office : celui que l’on a choisi, sinon celui des réglages de l’iPhone.
    private func choisirMaisons() async {
        let ici = Locale.current
        var m: [Genre: RayonVu] = [:]
        for g in Genre.allCases { m[g] = etalage.regions(g).maison(choisi: prefs.maisons[g], region: ici.region?.identifier, langue: ici.language.languageCode?.identifier) }
        maisons = m
        let (e, films, series, annee) = (etalage, m[.films], m[.series], Calendar.current.component(.year, from: Date()))
        vitrine = await Task.detached(priority: .userInitiated) { Vitrine(e, films: films, series: series, annee: annee) }.value
    }

    /// « Toujours ouvrir en premier »
    func habiter(_ g: Genre, _ r: RayonVu) {
        prefs.maisons[g] = r.id
        Task { await choisirMaisons() }
    }

    // MARK: Ce que l’on affiche

    /// Catégories d’un pays : les épinglées d’abord, dans l’ordre choisi, puis celui du fournisseur.
    func rangees(_ r: RayonVu) -> [Categorie] {
        let l = prefs.masquees.isEmpty ? r.categories : r.categories.filter { !prefs.masquees.contains($0.id) }
        if prefs.epinglees.isEmpty { return l }
        let mises = prefs.epinglees.compactMap { id in l.first { $0.id == id } }
        return mises.isEmpty ? l : mises + l.filter { k in !mises.contains { $0.id == k.id } }
    }

    /// Chaînes entre lesquelles on zappe.
    func chaines(_ g: Groupe) -> [Chaine] {
        switch g {
        case .favoris: prefs.chainesFavorites.compactMap(etalage.chaine)
        case let .categorie(id): etalage.chaines(categorie: id)
        case .toutes: etalage.catalogue.chaines
        }
    }

    /// Titres de Ma liste, du plus récent au plus ancien.
    var maListe: [Une] {
        prefs.maListe.compactMap { cle in
            let g: Genre = cle.hasPrefix("film:") ? .films : .series
            return etalage.oeuvre(g, String(cle.drop { $0 != ":" }.dropFirst())).map { Une(genre: g, oeuvre: $0) }
        }
    }

    var chargement: Bool { !ouvert || suivi.values.contains { $0.charge } }
    var erreur: String? { sources.compactMap { suivi[$0.id]?.erreur }.first }
    var vide: Bool { let c = etalage.catalogue; return c.chaines.isEmpty && c.films.isEmpty && c.series.isEmpty }
}

extension Genre {
    /// Le nom de l’onglet.
    var nom: String { switch self { case .direct: "Direct"; case .films: "Films"; case .series: "Séries" } }
    /// « 105 chaînes », « 1 film »
    func compter(_ n: Int) -> String {
        let quoi = switch self { case .direct: "chaîne"; case .films: "film"; case .series: "série" }
        return "\(Temps.nombre(n)) \(quoi)\(n > 1 ? "s" : "")"
    }
}
extension Categorie {
    /// « Cinema » pour « EU | FRANCE CINEMA ».
    var titre: String { court.isEmpty ? nom : court }
}
extension Chaine {
    var en4K: Bool { versions.contains { $0.qualite == .uhd } }
}
extension Une {
    /// « film:id », « serie:id » : la clé de Ma liste.
    var cle: String { Une.cle(genre, oeuvre.id) }
    static func cle(_ g: Genre, _ id: String) -> String { "\(g == .films ? "film" : "serie"):\(id)" }
}
