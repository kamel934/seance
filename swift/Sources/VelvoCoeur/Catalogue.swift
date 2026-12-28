import Foundation

// Le catalogue : ce que l’appli affiche, une fois les listes brutes des fournisseurs nettoyées.
// Chaque titre n’y figure qu’une fois ; ses différentes copies (4K, HD, VOST…) sont ses versions.

public enum Genre: String, Codable, Sendable, CaseIterable { case direct, films, series }

/// Une copie lisible d’un contenu.
public struct Version: Codable, Hashable, Sendable {
    public var source: String
    /// Numéro du flux chez un fournisseur Xtream.
    public var flux: String?
    /// Adresse complète, pour une liste M3U.
    public var adresse: String?
    /// Extension du fichier : mp4, mkv, m3u8…
    public var ext: String?
    public var entetes: [String: String]?
    public var qualite: Qualite?
    public var langue: Langue?
    public var pays: String?
    public var hdr: Bool
    public var hevc: Bool

    init(_ source: String, _ a: AccesFlux, _ e: Etiquettes) {
        (self.source, flux, adresse, ext, entetes) = (source, a.flux, a.adresse, a.ext, a.entetes)
        (qualite, langue, pays, hdr, hevc) = (e.qualite, e.langue, e.pays, e.hdr, e.hevc)
    }

    func memeCopie(_ b: Version) -> Bool { source == b.source && flux == b.flux && adresse == b.adresse }
}

public protocol Contenu: Identifiable, Sendable where ID == String {
    var id: String { get set }
    var categories: [String] { get set }
    var versions: [Version] { get set }
    /// Texte aplati pour la recherche.
    var cle: String { get }
    var adulte: Bool { get }
}

extension Contenu {
    mutating func ajouter(_ version: Version, _ nouvelles: [String]) {
        if !versions.contains(where: { $0.memeCopie(version) }) { versions.append(version) }
        ajouter(nouvelles)
    }
    mutating func ajouter(_ nouvelles: [String]) {
        for c in nouvelles where !categories.contains(c) { categories.append(c) }
    }
}

public struct Chaine: Contenu, Codable, Hashable {
    public var id: String
    public var nom: String
    public var numero: Int
    public var logo: String?
    /// Identifiant de la chaîne dans le guide TV.
    public var epg: String?
    /// Nombre de jours de rattrapage gardés par le fournisseur.
    public var rejeu: Int?
    public var categories: [String] = []
    public var versions: [Version] = []
    public var cle: String
    public var adulte = false
}

public struct EpisodeListe: Codable, Hashable, Sendable {
    public var saison: Int
    public var numero: Int
    public var titre: String?
    public var image: String?
    public var version: Version
}

/// Un film ou une série.
public struct Oeuvre: Contenu, Codable, Hashable {
    public var id: String
    public var titre: String
    public var annee: Int?
    public var affiche: String?
    public var note: Double?
    /// Date d’ajout par le fournisseur, en secondes ; ne sert qu’à ranger.
    public var ajout: Double = 0
    /// Identifiant chez TMDB, quand le fournisseur le donne.
    public var tmdb: String?
    public var categories: [String] = []
    public var versions: [Version] = []
    public var cle: String
    public var adulte = false
    public var fond: String?
    public var resume: String?
    public var genres: [String]?
    /// Épisodes déjà connus : seules les listes M3U les donnent d’avance.
    public var episodes: [EpisodeListe]?

    mutating func completer(_ b: OeuvreBrute) {
        affiche = affiche ?? b.affiche
        note = note ?? b.note
        ajout = max(ajout, b.ajout)
        fond = fond ?? b.fond
        resume = resume ?? b.resume
        genres = genres ?? b.genres
    }

    mutating func fondre(_ o: Oeuvre) {
        for v in o.versions { ajouter(v, []) }
        ajouter(o.categories)
        affiche = affiche ?? o.affiche
        note = note ?? o.note
        ajout = max(ajout, o.ajout)
        tmdb = tmdb ?? o.tmdb
        fond = fond ?? o.fond
        resume = resume ?? o.resume
        genres = genres ?? o.genres
        if let e = o.episodes { episodes = (episodes ?? []) + e }
    }
}

public struct Categorie: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var genre: Genre
    public var nom: String
    public var pays: String?
    public var adulte: Bool
    public var nombre = 0
    /// Nombre de listes du fournisseur réunies ici (« Action HD », « ACTION 4K »…).
    public var reunies = 1
}

public struct Catalogue: Codable, Sendable {
    public var chaines: [Chaine] = []
    public var films: [Oeuvre] = []
    public var series: [Oeuvre] = []
    public var categories: [Categorie] = []
    /// Adresses de guides TV (XMLTV) annoncées par la source.
    public var guides: [String] = []
    public var date = Date.distantPast
    /// Listes que le serveur n’a pas données la dernière fois : à redemander bientôt.
    public var manques: [Genre] = []
    public init() {}
}

// MARK: - Listes brutes

public struct AccesFlux: Sendable, Hashable {
    public var flux: String?
    public var adresse: String?
    public var ext: String?
    public var entetes: [String: String]?
}
struct EpisodeBrut: Sendable {
    var saison: Int, numero: Int, titre: String?, image: String?, acces: AccesFlux
}
struct OeuvreBrute: Sendable {
    var nom: String
    var annee: Int?
    var affiche: String?
    var note: Double?
    var ajout: Double = 0
    var categories: [String] = []
    var tmdb: String?
    var adulte = false
    var acces = AccesFlux()
    var fond: String?
    var resume: String?
    var genres: [String]?
    var episodes: [EpisodeBrut]?
}
struct ChaineBrute: Sendable {
    var nom: String
    var logo: String?
    var epg: String?
    var rejeu: Int?
    var categories: [String] = []
    var adulte = false
    var acces = AccesFlux()
}
public struct Brut: Sendable {
    var categories: [(genre: Genre, cle: String, nom: String)] = []
    var chaines: [ChaineBrute] = []
    var films: [OeuvreBrute] = []
    var series: [OeuvreBrute] = []
    var guides: [String] = []
    /// Listes que le serveur n’a pas pu donner.
    var manques: [Genre] = []
    var vide: Bool { chaines.isEmpty && films.isEmpty && series.isEmpty }
}

// MARK: - Construction

private func rang(_ l: Langue?) -> Int { switch l { case .vf: 0; case .multi: 1; case nil: 2; case .vost: 3; case .vo: 4 } }
private func rang(_ q: Qualite?) -> Int { switch q { case .uhd: 0; case .fhd: 1; case .hd: 2; case nil: 3; case .sd: 4; case .cam: 5 } }
private let francophones: Set<String> = ["FR", "BE", "CH", "CA", "AFR"]

/// La version proposée d’abord : en français, puis dans la meilleure image.
func avant(_ a: Version, _ b: Version) -> Bool {
    func note(_ v: Version) -> (Int, Int, Int) { (rang(v.langue) + (v.pays.map { !francophones.contains($0) } == true ? 2 : 0), rang(v.qualite), v.hdr ? 0 : 1) }
    return note(a) < note(b)
}

private struct Rangement {
    /// Clé brute du fournisseur → catégorie nettoyée.
    var parCle: [String: (id: String, lue: CategorieLue)] = [:]
    var liste: [Categorie] = []

    init(_ brut: Brut) {
        var places: [String: Int] = [:]
        for c in brut.categories {
            let lue = lireNomCategorie(c.nom)
            let id = "\(c.genre.rawValue):\(lue.cle)"
            if let i = places[id] { liste[i].reunies += 1 }
            else {
                places[id] = liste.count
                liste.append(Categorie(id: id, genre: c.genre, nom: lue.nom, pays: lue.etiquettes.pays, adulte: lue.adulte))
            }
            parCle["\(c.genre.rawValue):\(c.cle)"] = (id, lue)
        }
    }

    /// Catégories d’un contenu, et ce qu’elles disent de lui quand son nom ne le dit pas (langue, qualité, pays).
    func situer(_ genre: Genre, _ cles: [String]) -> (ids: [String], adulte: Bool, indices: Etiquettes) {
        var ids: [String] = []
        var adulte = true
        var indices = Etiquettes()
        for cle in cles {
            guard let r = parCle["\(genre.rawValue):\(cle)"] else { continue }
            if !ids.contains(r.id) { ids.append(r.id) }
            if !r.lue.adulte { adulte = false }
            indices.qualite = indices.qualite ?? r.lue.etiquettes.qualite
            indices.langue = indices.langue ?? r.lue.etiquettes.langue
            indices.pays = indices.pays ?? r.lue.etiquettes.pays
        }
        return (ids, adulte && !ids.isEmpty, indices)
    }
}

private extension Etiquettes {
    func completees(_ i: Etiquettes) -> Etiquettes {
        var e = self
        e.qualite = qualite ?? i.qualite
        e.langue = langue ?? i.langue
        e.pays = pays ?? i.pays
        return e
    }
}

/// Réunit films ou séries par titre et année, ou par fiche TMDB quand le fournisseur la donne.
private struct Reunion {
    private var parCle: [String: Int] = [:]
    private var parTmdb: [String: Int] = [:]
    private var parTitre: [String: [Int]] = [:]
    private var ordreTitres: [String] = []
    private var pris: Set<String> = []
    private(set) var liste: [Oeuvre] = []

    private func cleDatee(_ cle: String, _ annee: Int?) -> String { "\(cle)|\(annee.map(String.init) ?? "")" }

    private func trouver(_ cle: String, _ annee: Int?, _ tmdb: String?) -> Int? {
        if let tmdb, let i = parTmdb[tmdb] { return i }
        guard let i = parCle[cleDatee(cle, annee)] else { return nil }
        if let tmdb, let autre = liste[i].tmdb, autre != tmdb { return nil }
        return i
    }

    mutating func ranger(_ b: OeuvreBrute, _ source: String, _ genre: Genre, _ rangement: Rangement) {
        let lu = lireTitre(b.nom)
        let annee = lu.annee ?? b.annee
        let (ids, adulte, indices) = rangement.situer(genre, b.categories)
        let i: Int
        if let deja = trouver(lu.cle, annee, b.tmdb) { i = deja }
        else {
            // Deux œuvres peuvent porter le même nom la même année.
            let base = lu.cle.replacingOccurrences(of: " ", with: "-") + (annee.map { "-\($0)" } ?? "")
            var id = base
            if pris.contains(base), let t = b.tmdb { id = "\(base)-tmdb\(t)" }
            var n = 2
            while pris.contains(id) { id = "\(base)-\(n)"; n += 1 }
            pris.insert(id)
            i = liste.count
            liste.append(Oeuvre(id: id, titre: lu.titre, annee: annee, cle: lu.cle, adulte: b.adulte || adulte))
        }
        relier(i, lu.cle, annee, b.tmdb)
        liste[i].completer(b)
        let commun = lu.etiquettes.completees(indices)
        if let episodes = b.episodes {
            liste[i].episodes = (liste[i].episodes ?? []) + episodes.map { EpisodeListe(saison: $0.saison, numero: $0.numero, titre: $0.titre, image: $0.image, version: Version(source, $0.acces, commun)) }
            liste[i].ajouter(ids)
        } else { liste[i].ajouter(Version(source, b.acces, commun), ids) }
    }

    private mutating func relier(_ i: Int, _ cle: String, _ annee: Int?, _ tmdb: String?) {
        let k = cleDatee(cle, annee)
        if parCle[k] == nil { parCle[k] = i }
        if parTitre[cle] == nil { ordreTitres.append(cle) }
        if parTitre[cle]?.contains(i) != true { parTitre[cle, default: []].append(i) }
        if let tmdb, liste[i].tmdb == nil {
            liste[i].tmdb = tmdb
            parTmdb[tmdb] = i
        }
    }

    /// « Titanic » sans année rejoint « Titanic (1997) » quand il n’y a qu’un seul Titanic daté.
    mutating func rapprocherSansAnnee() -> [Oeuvre] {
        var absorbes: Set<Int> = []
        for titre in ordreTitres {
            guard let memes = parTitre[titre], memes.count == 2 else { continue }
            let (date, sans) = liste[memes[0]].annee != nil ? (memes[0], memes[1]) : (memes[1], memes[0])
            if liste[date].annee == nil || liste[sans].annee != nil || absorbes.contains(date) || absorbes.contains(sans) { continue }
            liste[date].fondre(liste[sans])
            absorbes.insert(sans)
        }
        return absorbes.isEmpty ? liste : liste.enumerated().filter { !absorbes.contains($0.offset) }.map(\.element)
    }
}

/// Un calcul long : à lancer hors du fil principal. S’arrête si la tâche est annulée.
func construireCatalogue(_ brut: Brut, source: String, date: Date = Date()) throws -> Catalogue {
    let rangement = Rangement(brut)
    var c = Catalogue()

    var places: [String: Int] = [:]
    for (n, b) in brut.chaines.enumerated() {
        if n % 500 == 0 { try Task.checkCancellation() }
        let lue = lireNomChaine(b.nom)
        if lue.separateur { continue }
        let (ids, adulte, indices) = rangement.situer(.direct, b.categories)
        var e = lue.etiquettes
        e.qualite = e.qualite ?? indices.qualite
        e.pays = e.pays ?? indices.pays
        let id = cleChaine(lue.nom, e.pays)
        let i = places[id] ?? c.chaines.count
        if places[id] == nil {
            places[id] = i
            c.chaines.append(Chaine(id: id, nom: lue.nom, numero: i + 1, cle: plat(lue.nom), adulte: b.adulte || adulte))
        }
        c.chaines[i].logo = c.chaines[i].logo ?? b.logo
        c.chaines[i].epg = c.chaines[i].epg ?? b.epg
        if let r = b.rejeu { c.chaines[i].rejeu = max(c.chaines[i].rejeu ?? 0, r) }
        c.chaines[i].ajouter(Version(source, b.acces, e), ids)
    }

    func reunir(_ brutes: [OeuvreBrute], _ genre: Genre) throws -> [Oeuvre] {
        var r = Reunion()
        for (n, b) in brutes.enumerated() {
            if n % 500 == 0 { try Task.checkCancellation() }
            r.ranger(b, source, genre, rangement)
        }
        return r.rapprocherSansAnnee()
    }
    c.films = try reunir(brut.films, .films)
    c.series = try reunir(brut.series, .series)
    c.categories = rangement.liste
    c.guides = brut.guides
    c.date = date
    c.manques = brut.manques
    return finir(c)
}

/// Trie les versions et compte les contenus de chaque catégorie ; les catégories vides disparaissent.
private func finir(_ entree: Catalogue) -> Catalogue {
    var c = entree
    var nombres: [String: Int] = [:]
    func passer<T: Contenu>(_ l: inout [T]) {
        for i in l.indices {
            if l[i].versions.count > 1 { l[i].versions = trierStable(l[i].versions, avant) }
            for k in l[i].categories { nombres[k, default: 0] += 1 }
        }
    }
    passer(&c.chaines)
    passer(&c.films)
    passer(&c.series)
    c.categories = c.categories.compactMap { k in
        guard let n = nombres[k.id], n > 0 else { return nil }
        var k = k
        k.nombre = n
        return k
    }
    return c
}

/// Garde l’ordre d’arrivée des éléments équivalents, ce que `sort` ne promet pas.
func trierStable<T>(_ l: [T], _ avant: (T, T) -> Bool) -> [T] {
    l.enumerated().sorted { avant($0.element, $1.element) || (!avant($1.element, $0.element) && $0.offset < $1.offset) }.map(\.element)
}

/// Après une actualisation incomplète, reprend de l’ancien catalogue les listes qui ne sont pas arrivées.
public func completer(_ nouveau: Catalogue, avec ancien: Catalogue?) -> Catalogue {
    guard let ancien, !nouveau.manques.isEmpty else { return nouveau }
    var c = nouveau
    for genre in nouveau.manques {
        let rangees = ancien.categories.filter { $0.genre == genre }
        func garder<T>(_ liste: WritableKeyPath<Catalogue, [T]>) -> Bool {
            // Seules les catégories ont manqué, et on n’en avait pas : la nouvelle liste vaut mieux.
            if ancien[keyPath: liste].isEmpty || (!nouveau[keyPath: liste].isEmpty && rangees.isEmpty) { return false }
            c[keyPath: liste] = ancien[keyPath: liste]
            return true
        }
        let reprise = switch genre { case .direct: garder(\.chaines); case .films: garder(\.films); case .series: garder(\.series) }
        if reprise { c.categories = c.categories.filter { $0.genre != genre } + rangees }
    }
    return c
}

/// Réunit plusieurs sources en un seul catalogue : un titre présent partout n’apparaît qu’une fois.
public func fusionner(_ catalogues: [Catalogue]) -> Catalogue {
    if catalogues.count == 1 { return catalogues[0] }
    func reunir<T: Contenu>(_ listes: [[T]], _ fondre: (inout T, T) -> Void) -> [T] {
        var places: [String: Int] = [:]
        var sortie: [T] = []
        for x in listes.joined() {
            if let i = places[x.id] { fondre(&sortie[i], x) }
            else { places[x.id] = sortie.count; sortie.append(x) }
        }
        return sortie
    }
    var c = Catalogue()
    var places: [String: Int] = [:]
    for a in catalogues {
        for g in a.guides where !c.guides.contains(g) { c.guides.append(g) }
        for k in a.categories {
            if let i = places[k.id] { c.categories[i].reunies += k.reunies }
            else { places[k.id] = c.categories.count; c.categories.append(k) }
        }
    }
    c.chaines = reunir(catalogues.map(\.chaines)) { dans, x in
        for v in x.versions { dans.ajouter(v, []) }
        dans.ajouter(x.categories)
        dans.logo = dans.logo ?? x.logo
        dans.epg = dans.epg ?? x.epg
        dans.rejeu = dans.rejeu ?? x.rejeu
    }
    for i in c.chaines.indices { c.chaines[i].numero = i + 1 }
    c.films = reunir(catalogues.map(\.films)) { $0.fondre($1) }
    c.series = reunir(catalogues.map(\.series)) { $0.fondre($1) }
    c.date = catalogues.map(\.date).min() ?? .distantPast
    return finir(c)
}

// MARK: - Ce que l’utilisateur choisit de voir

public struct LangueProposee: Identifiable, Sendable, Equatable {
    public var id: String
    public var nom: String
    public var nombre: Int
}

extension Catalogue {
    /// Langues et pays présents, du plus fourni au moins fourni.
    public var langues: [LangueProposee] {
        var ordre: [String] = []
        var nombres: [String: Int] = [:]
        for k in categories where !k.adulte {
            guard let p = k.pays else { continue }
            if nombres[p] == nil { ordre.append(p) }
            nombres[p, default: 0] += k.nombre
        }
        return trierStable(ordre.map { LangueProposee(id: $0, nom: nomPays($0), nombre: nombres[$0] ?? 0) }) { $0.nombre > $1.nombre }
    }

    /// Ne garde que les langues choisies. Ce dont on ignore la langue reste visible : rien ne disparaît sans raison.
    public func filtre(pays: [String], adultes: Bool) -> Catalogue {
        // Un choix fait pour une autre source, sans rien qui y réponde ici, masquerait tout.
        let connus = pays.contains { p in categories.contains { $0.pays == p && !$0.adulte } }
        if !connus && adultes { return self }
        let choisis = connus ? Set(pays) : []
        func voulu(_ p: String?) -> Bool { choisis.isEmpty || p.map(choisis.contains) ?? true }
        var c = self
        c.categories = categories.filter { (adultes || !$0.adulte) && voulu($0.pays) }
        let visibles = Set(c.categories.map(\.id))
        func garder<T: Contenu>(_ l: [T]) -> [T] {
            l.filter { x in (adultes || !x.adulte) && (x.categories.isEmpty ? choisis.isEmpty || x.versions.contains { voulu($0.pays) } : x.categories.contains(where: visibles.contains)) }
        }
        c.chaines = garder(chaines)
        c.films = garder(films)
        c.series = garder(series)
        return c
    }
}

extension Version {
    /// Ce qui distingue une version pour l’utilisateur, à retenir d’une visite à l’autre. Jamais l’adresse : elle contient souvent ses codes.
    public var signature: String { sansFormat + "|" + (ext ?? "") }
    private var sansFormat: String { [source, langue?.rawValue ?? "", pays ?? "", qualite?.rawValue ?? "", hdr ? "HDR" : ""].joined(separator: "|") }

    /// « 4K HDR » et « Français » : les deux lignes d’une version.
    public var description: (image: String, langue: String) {
        let image = switch qualite { case .uhd: "4K"; case .fhd: "Full HD"; case .hd: "HD"; case .sd: "SD"; case .cam: "Filmé en salle"; case nil: "Qualité standard" }
        let parlee = switch langue { case .vf: "Français"; case .vost: "Version originale sous-titrée"; case .vo: "Version originale"; case .multi: "Plusieurs langues"; case nil: pays.map(nomPays) ?? "" }
        return (image + (hdr && qualite != nil && qualite != .cam ? " HDR" : ""), parlee)
    }

    fileprivate func memeSansFormat(_ choix: String) -> Bool { choix.lastIndex(of: "|").map { sansFormat == choix[..<$0] } ?? false }
}

extension [Version] {
    /// La version choisie lors d’une visite précédente ou, à défaut, la même dans un autre format.
    public func retrouver(_ choix: String?) -> Version? {
        guard let choix else { return nil }
        return first { $0.signature == choix } ?? first { $0.memeSansFormat(choix) }
    }

    /// Les versions qui se distinguent vraiment : deux copies identiques n’en font qu’une.
    public var distinctes: [Version] {
        var vues: Set<String> = []
        return filter { vues.insert($0.signature).inserted }
    }

    /// Petites étiquettes d’une fiche : « 4K », « VF »…
    public var etiquettes: [String] {
        let q = Set(compactMap(\.qualite))
        let meilleure = [Qualite.uhd, .fhd, .hd, .sd, .cam].first(where: q.contains).map { $0 == .fhd ? "HD" : $0 == .cam ? "Salle" : $0.rawValue }
        let l = Set(compactMap { $0.langue ?? ($0.pays == "FR" ? .vf : nil) })
        return [meilleure].compactMap { $0 } + [Langue.vf, .multi, .vost, .vo].filter(l.contains).prefix(2).map(\.rawValue)
    }
}
