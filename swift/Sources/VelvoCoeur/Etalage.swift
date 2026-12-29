import Foundation

/// Le catalogue prêt à montrer : rangé par pays, avec le contenu et les images de chaque catégorie.
/// Un calcul long, à faire hors du fil principal.
public struct Etalage: Sendable {
    /// Films et séries y sont rangés du plus récent au plus ancien.
    public private(set) var catalogue = Catalogue()
    private var parGenre: [Genre: [Region]] = [:]
    private var parCle: [String: Categorie] = [:]
    /// Place de chaque contenu dans sa liste.
    private var places: [Genre: [String: Int]] = [:]
    private var contenus: [String: [Int]] = [:]
    private var illustrations: [String: [String]] = [:]
    /// Affiche de chaque titre aplati : un film du catalogue prête la sienne au programme télé du même nom.
    private var parTitre: [String: String] = [:]

    public init() {}

    public init(_ c: Catalogue) {
        catalogue = c
        catalogue.films = c.films.triees(.ajout)
        catalogue.series = c.series.triees(.ajout)
        for g in Genre.allCases { parGenre[g] = c.regions(g) }
        parCle = Dictionary(c.categories.map { ($0.id, $0) }) { a, _ in a }
        ranger(catalogue.chaines, .direct)
        ranger(catalogue.films, .films)
        ranger(catalogue.series, .series)
        for g in Genre.allCases { illustrer(g) }
        for l in [catalogue.films, catalogue.series] { for x in l { if let a = x.affiche, !x.adulte, parTitre[x.cle] == nil { parTitre[x.cle] = a } } }
    }

    private mutating func ranger<T: Contenu>(_ l: [T], _ g: Genre) {
        var p = [String: Int](minimumCapacity: l.count)
        for (i, x) in l.enumerated() {
            p[x.id] = i
            for k in x.categories { contenus[k, default: []].append(i) }
        }
        places[g] = p
    }

    /// Trois images par catégorie, différentes de celles des autres catégories du pays tant qu’il y en a, et trois de rechange ; puis autant par pays.
    private mutating func illustrer(_ g: Genre) {
        let c = catalogue
        func image(_ i: Int) -> String? { g == .direct ? c.chaines[i].logo : g == .films ? c.films[i].affiche : c.series[i].affiche }
        for r in (parGenre[g] ?? []).rayons {
            var prises: Set<String> = []
            var siennes: [[String]] = []
            for k in r.categories {
                var neuves: [String] = [], autres: [String] = []
                for i in (contenus[k.id] ?? []).prefix(80) {
                    guard let u = image(i), !neuves.contains(u), !autres.contains(u) else { continue }
                    if neuves.count < 3, prises.insert(u).inserted { neuves.append(u) } else if autres.count < 3 { autres.append(u) }
                    if neuves.count == 3, autres.count == 3 { break }
                }
                let l = neuves + autres
                illustrations[k.id] = l
                siennes.append(l)
            }
            // Une par catégorie d’abord : le pays montre sa variété.
            var duPays: [String] = []
            for n in 0..<6 { for l in siennes where n < l.count && duPays.count < 6 && !duPays.contains(l[n]) { duPays.append(l[n]) } }
            illustrations["\(g.rawValue)/\(r.id)"] = duPays
        }
    }

    // MARK: Rangement

    public func regions(_ g: Genre) -> [Region] { parGenre[g] ?? [] }
    public func rayon(_ g: Genre, _ id: String) -> RayonVu? { regions(g).lazy.flatMap(\.rayons).first { $0.id == id } }
    public func categorie(_ id: String) -> Categorie? { parCle[id] }
    /// Jusqu’à trois logos ou affiches, puis de quoi remplacer ceux qui seraient introuvables.
    public func images(_ categorie: String) -> [String] { illustrations[categorie] ?? [] }
    public func images(_ g: Genre, rayon: String) -> [String] { illustrations["\(g.rawValue)/\(rayon)"] ?? [] }

    public func affiche(titre: String) -> String? { parTitre[plat(titre)] }

    // MARK: Contenus

    public func chaine(_ id: String) -> Chaine? { places[.direct]?[id].map { catalogue.chaines[$0] } }
    public func oeuvre(_ g: Genre, _ id: String) -> Oeuvre? { g == .direct ? nil : places[g]?[id].map { oeuvres(g)[$0] } }
    public func oeuvres(_ g: Genre) -> [Oeuvre] { g == .films ? catalogue.films : g == .series ? catalogue.series : [] }
    public func chaines(categorie: String) -> [Chaine] { (contenus[categorie] ?? []).map { catalogue.chaines[$0] } }
    public func oeuvres(categorie: String, limite: Int = .max) -> [Oeuvre] {
        guard let g = parCle[categorie]?.genre, g != .direct else { return [] }
        let l = oeuvres(g)
        return (contenus[categorie] ?? []).prefix(limite).map { l[$0] }
    }

    private func reunis(_ r: RayonVu) -> [Int] {
        if r.categories.count == 1 { return contenus[r.categories[0].id] ?? [] }
        return Set(r.categories.flatMap { contenus[$0.id] ?? [] }).sorted()
    }
    /// Toutes les chaînes d’un pays, chacune une fois, dans l’ordre du fournisseur.
    public func chaines(_ r: RayonVu) -> [Chaine] { reunis(r).map { catalogue.chaines[$0] } }
    /// Films ou séries d’un pays, du plus récent au plus ancien.
    public func oeuvres(_ g: Genre, _ r: RayonVu, limite: Int = .max) -> [Oeuvre] {
        let l = oeuvres(g)
        return l.isEmpty ? [] : reunis(r).prefix(limite).map { l[$0] }
    }
}
