import Foundation
import VelvoCoeur

/// Ce que l’utilisateur a choisi, gardé d’une fois sur l’autre.
@Observable final class Preferences {
    /// « film:id » et « serie:id », du plus récent au plus ancien.
    var maListe: [String] = [] { didSet { garder() } }
    /// Dans l’ordre choisi.
    var chainesFavorites: [String] = [] { didSet { garder() } }
    /// Catégories mises en premier, dans l’ordre choisi.
    var epinglees: [String] = [] { didSet { garder() } }
    /// Catégories que l’on ne veut plus voir.
    var masquees: Set<String> = [] { didSet { garder() } }
    /// Préfixes du fournisseur que l’on ne garde pas, dans chaque genre. Un nouveau s’affiche donc de lui-même.
    var ecartes: [Genre: Set<String>] = [:] { didSet { garder() } }
    /// Le pays à ouvrir en premier dans chaque genre ; absent : celui des réglages de l’iPhone.
    var maisons: [Genre: String] = [:] { didSet { garder() } }
    /// Comment se rangent les catégories et ce qu’elles contiennent ; absent : en liste.
    var presentations: [Genre: Presentation] = [:] { didSet { garder() } }
    /// Les vidéos s’ouvrent couchées, même quand on tient l’iPhone debout.
    var enPaysage = true { didSet { garder() } }
    /// Le son continue quand on quitte l’appli ou que l’on éteint l’écran.
    var arrierePlan = false { didSet { garder() } }
    var avancements: Avancements = [:] { didSet { garder() } }
    /// Version choisie à la main : titre et signature.
    var versions: [String: String] = [:] { didSet { garder() } }
    var recherches: [String] = [] { didSet { garder() } }
    var derniereChaine: String? { didSet { garder() } }
    var tri = Tri.ajout { didSet { garder() } }
    var groupe: Groupe? { didSet { garder() } }
    /// Pour toutes les vidéos : au départ, la langue de l’iPhone.
    var langues = Preferences.languesDeDepart { didSet { garder() } }
    /// Les pistes choisies à la main, par chaîne, film ou série.
    var languesChoisies: [String: Langues] = [:] { didSet { garder() } }
    /// Le format de l’image, par chaîne, film ou série ; absent : entière.
    var formats: [String: Format] = [:] { didSet { garder() } }
    /// Ce que l’on a appris des fournisseurs.
    var hls = HabitudesHls() { didSet { if hls != oldValue { garder() } } }
    /// Source affichée ; `nil` : toutes.
    var source: String? { didSet { garder() } }
    /// Rappels programmés.
    var rappels: Set<String> = [] { didSet { garder() } }
    /// Séries suivies, par identifiant.
    var suivis: [String: Suivi] = [:] { didSet { garder() } }

    private struct Copie: Codable {
        var maListe: [String]?, chainesFavorites: [String]?, epinglees: [String]?, masquees: Set<String>?, ecartes: [Genre: Set<String>]?, maisons: [Genre: String]?
        var presentations: [Genre: Presentation]?, enPaysage: Bool?, arrierePlan: Bool?
        var avancements: Avancements?, versions: [String: String]?, recherches: [String]?, derniereChaine: String?, tri: Tri?, groupe: Groupe?
        var langues: Langues?, languesChoisies: [String: Langues]?, formats: [String: Format]?, hls: HabitudesHls?, source: String?, rappels: Set<String>?, suivis: [String: Suivi]?
    }
    @ObservationIgnored private var attente: Task<Void, Never>?
    @ObservationIgnored private var pret = false
    /// Dans la sauvegarde de l’iPhone : contrairement au catalogue, tout ceci serait perdu.
    private static let fichier = URL.documentsDirectory.appending(path: "preferences.json")
    private static var languesDeDepart: Langues {
        let l = langueProposee(Locale.preferredLanguages)
        return Langues(audio: l, textes: .siBesoin, lue: l)
    }

    init() {
        if let d = try? Data(contentsOf: Self.fichier), let c = try? JSONDecoder().decode(Copie.self, from: d) {
            (maListe, chainesFavorites, epinglees, masquees) = (c.maListe ?? [], c.chainesFavorites ?? [], c.epinglees ?? [], c.masquees ?? [])
            (ecartes, maisons, avancements, versions) = (c.ecartes ?? [:], c.maisons ?? [:], c.avancements ?? [:], c.versions ?? [:])
            (presentations, enPaysage, arrierePlan) = (c.presentations ?? [:], c.enPaysage ?? true, c.arrierePlan ?? false)
            (recherches, derniereChaine, tri, groupe) = (c.recherches ?? [], c.derniereChaine, c.tri ?? .ajout, c.groupe)
            (langues, languesChoisies, formats) = (c.langues ?? langues, c.languesChoisies ?? [:], c.formats ?? [:])
            (hls, source, rappels, suivis) = (c.hls ?? HabitudesHls(), c.source, c.rappels ?? [], c.suivis ?? [:])
        }
        pret = true
    }

    private func garder() {
        guard pret else { return }
        attente?.cancel()
        attente = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { ecrire() }
        }
    }

    /// Tout de suite : l’appli part en arrière-plan.
    func ecrire() {
        let c = Copie(maListe: maListe, chainesFavorites: chainesFavorites, epinglees: epinglees, masquees: masquees, ecartes: ecartes, maisons: maisons, presentations: presentations, enPaysage: enPaysage, arrierePlan: arrierePlan, avancements: avancements, versions: versions, recherches: recherches, derniereChaine: derniereChaine, tri: tri, groupe: groupe, langues: langues, languesChoisies: languesChoisies, formats: formats, hls: hls, source: source, rappels: rappels, suivis: suivis)
        try? JSONEncoder().encode(c).write(to: Self.fichier, options: .atomic)
    }

    func presentation(_ g: Genre) -> Presentation { presentations[g] ?? .liste }
    func basculerListe(_ cle: String) { if maListe.contains(cle) { maListe.removeAll { $0 == cle } } else { maListe.insert(cle, at: 0) } }
    /// Une nouvelle favorite se range après les autres : l’ordre choisi ne bouge pas.
    func basculerFavorite(_ id: String) {
        if chainesFavorites.contains(id) { chainesFavorites.removeAll { $0 == id } } else { chainesFavorites.append(id) }
    }
    func epingler(_ id: String) {
        if epinglees.contains(id) { epinglees.removeAll { $0 == id } } else {
            epinglees.append(id)
            masquees.remove(id)
        }
    }
    func masquer(_ id: String) {
        if masquees.contains(id) { masquees.remove(id) } else {
            masquees.insert(id)
            epinglees.removeAll { $0 == id }
        }
    }
    func retenirRecherche(_ t: String) {
        let t = t.trimmingCharacters(in: .whitespaces)
        if t.count > 1 { recherches = Array(([t] + recherches.filter { $0.lowercased() != t.lowercased() }).prefix(8)) }
    }
    /// Une appli neuve.
    func oublierTout() {
        (maListe, chainesFavorites, epinglees, masquees, ecartes, maisons) = ([], [], [], [], [:], [:])
        (presentations, enPaysage, arrierePlan) = ([:], true, false)
        (avancements, versions, recherches, derniereChaine, tri, groupe) = ([:], [:], [], nil, .ajout, nil)
        (langues, languesChoisies, formats) = (Self.languesDeDepart, [:], [:])
        (hls, source, rappels, suivis) = (HabitudesHls(), nil, [], [:])
    }
    func oublierReprise(_ r: Repere) { avancements = avancements.filter { $0.value.repere.genre != r.genre || $0.value.repere.id != r.id } }
}
