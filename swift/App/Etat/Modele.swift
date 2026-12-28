import SwiftUI
import VelvoCoeur

struct Index: Sendable {
    var chaines: [String: Chaine] = [:]
    var films: [String: Oeuvre] = [:]
    var series: [String: Oeuvre] = [:]
    var categories: [String: Categorie] = [:]
    nonisolated init(_ c: Catalogue = Catalogue()) {
        chaines = Dictionary(c.chaines.map { ($0.id, $0) }) { a, _ in a }
        films = Dictionary(c.films.map { ($0.id, $0) }) { a, _ in a }
        series = Dictionary(c.series.map { ($0.id, $0) }) { a, _ in a }
        categories = Dictionary(c.categories.map { ($0.id, $0) }) { a, _ in a }
    }
}

struct SuiviSource: Equatable {
    var charge = false
    var avancee: Avancee?
    var erreur: String?
}

/// Tout ce que montre l’appli.
@Observable final class Modele {
    let prefs = Preferences()
    @ObservationIgnored private(set) lazy var guide = LeGuide(self)
    @ObservationIgnored private(set) lazy var fiches = LesFiches(self)
    @ObservationIgnored private(set) lazy var lecture = Lecture(self)

    private(set) var sources: [Source] = []
    private(set) var parSource: [String: Catalogue] = [:]
    private(set) var suivi: [String: SuiviSource] = [:]
    /// Le catalogue de la source choisie, dans les langues choisies, sans les catégories masquées.
    private(set) var catalogue = Catalogue()
    private(set) var index = Index()
    private(set) var langues: [LangueProposee] = []
    private(set) var languesChoisies: [String] = []
    /// Contenu de chaque catégorie, dans l’ordre du catalogue.
    private(set) var parCategorie: [String: [Oeuvre]] = [:]
    /// Les catalogues enregistrés ont été relus.
    private(set) var ouvert = false
    /// L’heure, qui avance toute seule à l’écran.
    private(set) var maintenant = Date()
    @ObservationIgnored private var travaux: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var calcul = 0

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["VELVO_REMISE"] == "1" { remettreAZero() }
        #endif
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
        (prefs.maListe, prefs.chainesFavorites, prefs.epinglees, prefs.masquees, prefs.langues) = ([], [], [], [], nil)
        (prefs.avancements, prefs.recherches, prefs.derniereChaine, prefs.groupe, prefs.source) = ([:], [], nil, nil, nil)
    }
    #endif

    // MARK: Sources

    private func garderSources() { Coffre.ecrire("sources", try? JSONEncoder().encode(sources)) }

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

    func renommer(_ id: String, _ nom: String) {
        guard let i = sources.firstIndex(where: { $0.id == id }), !nom.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        sources[i].nom = nom
        garderSources()
    }

    func retirer(_ id: String) {
        travaux[id]?.cancel()
        travaux[id] = nil
        sources.removeAll { $0.id == id }
        garderSources()
        (parSource[id], suivi[id]) = (nil, nil)
        Fichiers.effacer("catalogue-\(id).json")
        Fichiers.effacer("guide-\(id).json")
        if prefs.source == id { prefs.source = nil }
        refaire()
    }

    // MARK: Chargement

    private func ouvrir() async {
        for s in sources {
            let nom = "catalogue-\(s.id).json"
            if let c = await Task.detached(operation: { Fichiers.lire(nom, Catalogue.self) }).value { parSource[s.id] = c }
        }
        await recalculer()
        ouvert = true
        rafraichir()
    }

    /// Actualise ce qui manque, est ancien ou incomplet, sans attendre pour afficher l’ancien.
    func rafraichir() {
        maintenant = Date()
        for s in sources {
            let c = parSource[s.id]
            if c == nil || Date().timeIntervalSince(c!.date) > (c!.manques.isEmpty ? 12 * 3600 : 600) { actualiser(s) }
        }
    }

    @discardableResult func actualiser(_ s: Source) -> Task<Void, Never> {
        if let t = travaux[s.id] { return t }
        suivi[s.id] = SuiviSource(charge: true)
        let t = Task {
            defer { travaux[s.id] = nil }
            do {
                let recu = try await chargerSource(s) { a in Task { @MainActor [weak self] in if self?.suivi[s.id]?.charge == true { self?.suivi[s.id]?.avancee = a } } }
                guard sources.contains(where: { $0.id == s.id }) else { return }
                let c = completer(recu, avec: parSource[s.id])
                parSource[s.id] = c
                await recalculer()
                suivi[s.id] = SuiviSource()
                Task.detached { Fichiers.ecrire("catalogue-\(s.id).json", c) }
                if let client = ClientXtream(s.acces), let compte = try? await client.connecter(), let i = sources.firstIndex(where: { $0.id == s.id }) {
                    (sources[i].fin, sources[i].connexions, sources[i].hls) = (compte.fin, compte.connexions, compte.hls)
                    garderSources()
                }
            } catch {
                if !Task.isCancelled { suivi[s.id] = SuiviSource(erreur: error.localizedDescription) }
            }
        }
        travaux[s.id] = t
        return t
    }

    /// Un réglage a changé : le catalogue affiché est à refaire.
    func refaire() { Task { await recalculer() } }

    private func recalculer() async {
        calcul += 1
        let celui = calcul
        let voulus = sources.filter { prefs.source == nil || $0.id == prefs.source }.compactMap { parSource[$0.id] }
        let (choix, adultes, masquees) = (prefs.langues, prefs.adultes, prefs.masquees)
        let r = await Task.detached(priority: .userInitiated) { () -> (Catalogue, Index, [LangueProposee], [String], [String: [Oeuvre]]) in
            let reuni = voulus.count == 1 ? voulus[0] : fusionner(voulus)
            let proposees = reuni.langues
            let codes = proposees.map(\.id)
            // Sans choix : le français d’abord, s’il y en a. Sinon tout.
            let choisies = (choix ?? (codes.count > 1 && codes.contains("FR") ? ["FR"] : [])).filter(codes.contains)
            var c = reuni.filtre(pays: choisies, adultes: adultes)
            if !masquees.isEmpty {
                func visible(_ l: [String]) -> Bool { l.isEmpty || !l.allSatisfy(masquees.contains) }
                c.chaines.removeAll { !visible($0.categories) }
                c.films.removeAll { !visible($0.categories) }
                c.series.removeAll { !visible($0.categories) }
            }
            var par: [String: [Oeuvre]] = [:]
            for o in c.films + c.series { for k in o.categories { par[k, default: []].append(o) } }
            return (c, Index(c), proposees, choisies, par)
        }.value
        guard celui == calcul else { return }
        (catalogue, index, langues, languesChoisies, parCategorie) = r
        guide.suivreCatalogue()
    }

    // MARK: Ce que l’on affiche

    /// Catégories d’un seul genre : les épinglées d’abord, puis l’ordre du fournisseur pour le direct, les plus fournies ailleurs.
    func categories(_ g: Genre, masquees: Bool = false) -> [Categorie] {
        let l = catalogue.categories.filter { $0.genre == g && prefs.masquees.contains($0.id) == masquees }
        if masquees { return l }
        let mises = prefs.epinglees.compactMap { id in l.first { $0.id == id } }
        let reste = l.filter { !prefs.epinglees.contains($0.id) }
        return mises + (g == .direct ? reste : reste.sorted { $0.nombre > $1.nombre })
    }

    func oeuvres(_ g: Genre) -> [Oeuvre] { g == .films ? catalogue.films : g == .series ? catalogue.series : [] }
    func oeuvre(_ g: Genre, _ id: String) -> Oeuvre? { g == .films ? index.films[id] : index.series[id] }

    var chargement: Bool { !ouvert || suivi.values.contains { $0.charge } }
    var erreur: String? { sources.compactMap { suivi[$0.id]?.erreur }.first }
    var vide: Bool { catalogue.chaines.isEmpty && catalogue.films.isEmpty && catalogue.series.isEmpty }
}
