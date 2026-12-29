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

/// Une saisie prête à comparer.
private struct Requete {
    let tout: String, mots: [String], colle: String

    init?(_ saisie: String) {
        tout = plat(saisie)
        if tout.isEmpty { return nil }
        mots = tout.split(separator: " ").map { " \($0)" }
        colle = tout.replacingOccurrences(of: " ", with: "")
    }

    /// Plus le rang est petit, meilleure est la correspondance ; `nil` : aucune.
    func rang(_ cle: String) -> Int? {
        if cle.hasPrefix(tout) { return 0 }
        let espace = " " + cle
        if mots.allSatisfy(espace.contains) { return sansArticle(cle).hasPrefix(tout) ? 1 : 2 }
        guard colle.count > 3 else { return nil }
        let serre = cle.replacingOccurrences(of: " ", with: "")
        if serre.hasPrefix(colle) { return 3 }
        return cle.contains(tout) || (mots.count > 1 && serre.contains(colle)) ? 4 : nil
    }

    func trier<T: Contenu>(_ l: [T], _ limite: Int) -> [T] {
        var trouves: [(T, Int)] = []
        for x in l { if let r = rang(x.cle) { trouves.append((x, r)) } }
        return trierStable(trouves) { ($0.1, $0.0.cle.utf16.count) < ($1.1, $1.0.cle.utf16.count) }.prefix(limite).map(\.0)
    }
}

extension Catalogue {
    /// Recherche dans tout le catalogue, à chaque lettre tapée.
    public func chercher(_ saisie: String, limite: Int = 300) -> Resultats {
        var r = Resultats()
        guard let q = Requete(saisie) else { return r }
        r.chaines = q.trier(chaines, limite)
        r.films = q.trier(films, limite)
        r.series = q.trier(series, limite)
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
            let titre = " " + plat(p.titre)
            if q.mots.allSatisfy(titre.contains) { trouves.append(Diffuse(chaine: c, programme: p)) }
        }
    }
    return Array(trierStable(trouves) { $0.programme.debut < $1.programme.debut }.prefix(limite))
}
