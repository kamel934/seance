import Foundation

// Ce que l’appli met en avant, dans quel ordre, et la recherche.

public enum Tri: String, Codable, CaseIterable, Sendable { case ajout, nom, annee, note }

private let article = Motif(#"^(?:le|la|les|l|un|une|des|the|a|an) (?=.)"#)
private func sansArticle(_ cle: String) -> String { article.remplacer(cle, par: "") }

extension [Oeuvre] {
    public func triees(_ tri: Tri) -> [Oeuvre] {
        switch tri {
        case .nom: trierStable(map { ($0, sansArticle($0.cle)) }) { $0.1 < $1.1 }.map(\.0)
        case .ajout: trierStable(self) { $0.ajout > $1.ajout }
        case .annee: trierStable(self) { ($0.annee ?? 0, $0.ajout) > ($1.annee ?? 0, $1.ajout) }
        case .note: trierStable(self) { ($0.note ?? 0, $0.ajout) > ($1.note ?? 0, $1.ajout) }
        }
    }
}

public struct Une: Identifiable, Sendable, Hashable {
    public var genre: Genre
    public var oeuvre: Oeuvre
    public var id: String { "\(genre.rawValue):\(oeuvre.id)" }
    public init(genre: Genre, oeuvre: Oeuvre) { (self.genre, self.oeuvre) = (genre, oeuvre) }
}

/// Cinq titres pour le haut de l’accueil : des ajouts récents, sortis récemment, avec une affiche.
/// Les deux listes arrivent déjà rangées par date d’ajout.
public func aLaUne(films: [Oeuvre], series: [Oeuvre], annee: Int) -> [Une] {
    func choisir(_ l: [Oeuvre], _ genre: Genre) -> [Une] {
        let montrables = l.lazy.filter { $0.affiche != nil && !$0.adulte && !(!$0.versions.isEmpty && $0.versions.allSatisfy { $0.qualite == .cam }) }.prefix(400)
        let recents = montrables.filter { ($0.annee ?? 0) >= annee - 1 }
        let autres = montrables.filter { ($0.annee ?? 0) < annee - 1 }
        return (Array(recents) + Array(autres)).prefix(5).map { Une(genre: genre, oeuvre: $0) }
    }
    let f = choisir(films, .films), s = choisir(series, .series)
    return Array((f.prefix(3) + s.prefix(1) + f.dropFirst(3) + s.dropFirst()).prefix(5))
}

/// Débuts de mots qui désignent un genre ; « Nouveautés », « 4K » ou « Netflix » n’en sont pas.
private let motsGenres = Motif(#"\b(?:action|aventur|adventur|animation|anime|arts martiaux|biograph|biopic|comed|crim|docu|dram|enfant|epouvante|espion|famil|fantas|guerre|histoire|histor|horr|humour|kids|manga|music|myster|noel|polar|polic|roman|science fiction|sci fi|sf\b|sport|suspense|thriller|war\b|western)"#)
private func genresDe(_ nom: String) -> [String] { motsGenres.tous(plat(nom)).map(\.tout) }

/// Des titres du même genre et du même pays ou, quand le genre est inconnu, simplement rangés au même endroit.
public func proches(de ouvert: Oeuvre, dans l: [Oeuvre], categories: [Categorie], genres: [String] = [], combien: Int = 12) -> (memeGenre: Bool, titres: [Oeuvre]) {
    let ici = categories.filter { ouvert.categories.contains($0.id) }
    let siens = Set((ici.map(\.nom) + genres).flatMap(genresDe)), rayons = Set(ici.map(\.rayon))
    var points: [String: Int] = [:]
    for k in categories where rayons.contains(k.rayon) {
        let communs = genresDe(k.nom).filter(siens.contains).count
        if communs > 0 { points[k.id] = communs }
    }
    let memeGenre = !points.isEmpty
    if !memeGenre { for c in ouvert.categories { points[c] = 1 } }
    var trouves: [(x: Oeuvre, n: Int)] = []
    for x in l where x.id != ouvert.id && x.affiche != nil {
        let n = x.categories.reduce(0) { $0 + (points[$1] ?? 0) }
        if n > 0 { trouves.append((x, n)) }
    }
    return (memeGenre, trierStable(trouves) { ($0.n, $0.x.ajout) > ($1.n, $1.x.ajout) }.prefix(combien).map(\.x))
}

/// Une image différente pour chaque catégorie : l’affiche d’un de ses derniers ajouts. La liste arrive rangée par date d’ajout.
public func illustrer(_ categories: [Categorie], avec l: [Oeuvre]) -> [String: String] {
    var images: [String: String] = [:]
    var prises: Set<String> = []
    var voulues = Set(categories.map(\.id))
    for x in l {
        if voulues.isEmpty { break }
        guard let a = x.affiche, !prises.contains(a), let c = x.categories.first(where: voulues.contains) else { continue }
        images[c] = a
        prises.insert(a)
        voulues.remove(c)
    }
    return images
}

// MARK: - Recherche

public struct Resultats: Sendable {
    public var chaines: [Chaine] = []
    public var films: [Oeuvre] = []
    public var series: [Oeuvre] = []
    public init() {}
    public var vide: Bool { chaines.isEmpty && films.isEmpty && series.isEmpty }
}

/// Une saisie prête à comparer. Octet par octet : tout le catalogue est relu à chaque lettre tapée.
struct Requete {
    private typealias Octets = UnsafeBufferPointer<UInt8>
    private let tout: [UInt8], mots: [[UInt8]]
    /// Les mots attachés : « starwars » trouve « star wars ».
    private let colle: [UInt8]
    private let longue: Bool
    private static let articles = ["le", "la", "les", "l", "un", "une", "des", "the", "a", "an"].map { Array("\($0) ".utf8) }

    init?(_ saisie: String) {
        let s = plat(saisie)
        if s.isEmpty { return nil }
        let serre = s.replacingOccurrences(of: " ", with: "")
        tout = Array(s.utf8)
        mots = s.split(separator: " ").map { Array($0.utf8) }
        colle = Array(serre.utf8)
        longue = serre.count > 3
    }

    /// Plus le rang est petit, meilleure est la correspondance ; `nil` : aucune.
    func rang(_ cle: String) -> Int? {
        var cle = cle
        return cle.withUTF8 { c -> Int? in
            if Self.la(tout, c, 0) { return 0 }
            if mots.allSatisfy({ Self.commenceUnMot($0, c) }) {
                let article = Self.articles.first { $0.count < c.count && Self.la($0, c, 0) }
                return article.map { Self.la(tout, c, $0.count) } == true ? 1 : 2
            }
            if !longue { return nil }
            if Self.laSansEspaces(colle, c, 0) { return 3 }
            if c.indices.contains(where: { Self.la(tout, c, $0) }) { return 4 }
            return mots.count > 1 && c.indices.contains(where: { c[$0] != 32 && Self.laSansEspaces(colle, c, $0) }) ? 4 : nil
        }
    }

    /// Chaque mot de la saisie commence un mot de ce texte.
    func convient(_ cle: String) -> Bool {
        var cle = cle
        return cle.withUTF8 { c in mots.allSatisfy { Self.commenceUnMot($0, c) } }
    }

    /// Ce texte se trouve-t-il à cet endroit ?
    private static func la(_ m: [UInt8], _ c: Octets, _ i: Int) -> Bool {
        guard i + m.count <= c.count else { return false }
        for j in m.indices where c[i + j] != m[j] { return false }
        return true
    }
    private static func laSansEspaces(_ m: [UInt8], _ c: Octets, _ i: Int) -> Bool {
        var i = i
        for o in m {
            while i < c.count, c[i] == 32 { i += 1 }
            guard i < c.count, c[i] == o else { return false }
            i += 1
        }
        return true
    }
    private static func commenceUnMot(_ m: [UInt8], _ c: Octets) -> Bool { c.indices.contains { ($0 == 0 || c[$0 - 1] == 32) && la(m, c, $0) } }

    /// À correspondance égale, ce qui est rangé dans les catégories `chez` passe devant, puis le titre le plus court.
    func trier<T: Contenu>(_ l: [T], _ limite: Int, chez: Set<String>, qualite: QualiteDemandee? = nil) -> [T] {
        var trouves: [(ordre: Int, i: Int)] = []
        for i in l.indices {
            guard let r = rang(l[i].cle) ?? qualite?.rang(l[i]) else { continue }
            let loin = l[i].categories.contains(where: chez.contains) ? 0 : 1
            // Une qualité seule garde l’ordre de la liste : les films les plus récents d’abord.
            let longueur = r == QualiteDemandee.seule ? 0 : min(l[i].cle.utf8.count, 9_999)
            trouves.append(((r * 2 + loin) * 10_000 + longueur, i))
        }
        trouves.sort { ($0.ordre, $0.i) < ($1.ordre, $1.i) }
        return trouves.prefix(limite).map { l[$0.i] }
    }
}

/// La qualité tapée dans une recherche : « tf1 4k ». Les titres en sont nettoyés : elle se lit sur leurs versions.
struct QualiteDemandee {
    /// Rang d’un contenu trouvé pour sa seule qualité, après tous ceux dont le titre convient.
    static let seule = 10
    /// Du mieux, c’est encore ce que l’on demande : « hd » trouve aussi la 4K.
    private static let ecrites: [String: [Qualite]] = [
        "4k": [.uhd], "uhd": [.uhd], "2160p": [.uhd],
        "fhd": [.uhd, .fhd], "1080p": [.uhd, .fhd],
        "hd": [.uhd, .fhd, .hd], "720p": [.uhd, .fhd, .hd],
    ]
    private let voulues: [Qualite]
    /// Le reste de la saisie ; absent quand on n’a tapé qu’une qualité.
    private let titre: Requete?

    init?(_ saisie: String) {
        let s = plat(saisie).replacingOccurrences(of: "ultra hd", with: "uhd").replacingOccurrences(of: "full hd", with: "fhd")
        let mots = s.split(separator: " ").map(String.init)
        guard let q = mots.compactMap({ Self.ecrites[$0] }).first else { return nil }
        voulues = q
        titre = Requete(mots.filter { Self.ecrites[$0] == nil }.joined(separator: " "))
    }

    /// Un titre qui n’existe pas dans cette qualité passe après ceux qui l’ont, plutôt que de ne rien montrer.
    func rang<T: Contenu>(_ x: T) -> Int? {
        guard let titre else { return existe(x) ? Self.seule : nil }
        guard let r = titre.rang(x.cle) else { return nil }
        return existe(x) ? r : r + 5
    }

    private func existe<T: Contenu>(_ x: T) -> Bool { x.versions.contains { v in v.qualite.map { voulues.contains($0) } ?? false } }
}

extension Catalogue {
    /// Recherche dans tout le catalogue, à chaque lettre tapée. `chez` : les catégories du pays de l’utilisateur.
    public func chercher(_ saisie: String, limite: Int = 300, chez: Set<String> = []) -> Resultats {
        var r = Resultats()
        guard let q = Requete(saisie) else { return r }
        let qualite = QualiteDemandee(saisie)
        r.chaines = q.trier(chaines, limite, chez: chez, qualite: qualite)
        r.films = q.trier(films, limite, chez: chez, qualite: qualite)
        r.series = q.trier(series, limite, chez: chez, qualite: qualite)
        return r
    }
}

public struct Diffuse: Sendable, Hashable, Identifiable {
    public var chaine: Chaine
    public var programme: Programme
    public var id: String { "\(chaine.id)@\(programme.debut.timeIntervalSince1970)" }
    public init(chaine: Chaine, programme: Programme) { (self.chaine, self.programme) = (chaine, programme) }
}

/// Programmes en cours ou à venir dont le titre contient tous les mots, les plus proches d’abord.
public func chercherProgrammes(_ guide: GuideTV, _ chaines: [Chaine], _ saisie: String, maintenant: Date, limite: Int = 60) -> [Diffuse] {
    guard let q = Requete(saisie) else { return [] }
    var trouves: [Diffuse] = []
    for c in chaines {
        for p in guide[c.id] ?? [] where p.fin > maintenant {
            if q.convient(plat(p.titre)) { trouves.append(Diffuse(chaine: c, programme: p)) }
        }
    }
    return Array(trierStable(trouves) { $0.programme.debut < $1.programme.debut }.prefix(limite))
}
