import Foundation

// L’Annuaire : tout le catalogue dans une seule liste, par région, par pays, puis par catégorie.

/// Un pays, ou un préfixe non subdivisé, avec ses catégories dans l’ordre du fournisseur.
public struct RayonVu: Identifiable, Sendable, Equatable {
    public var rayon: Rayon
    public var categories: [Categorie]
    public var id: String { rayon.id }
    /// « France » sous « EU », « FR » quand le préfixe n’a pas de pays.
    public var nom: String { rayon.nom.isEmpty ? rayon.prefixe ?? "Autres" : rayon.nom }
}

/// Un préfixe et ses pays : « EU » et ses trente-neuf pays.
public struct Region: Identifiable, Sendable, Equatable {
    public var id: String
    public var nom: String
    public var rayons: [RayonVu]
}

extension Catalogue {
    /// Les régions d’un genre, dans l’ordre du fournisseur ; ce qui est réservé aux adultes vient en dernier.
    public func regions(_ g: Genre) -> [Region] {
        var regions: [Region] = []
        var ou: [String: Int] = [:]
        var rangs: [String: Int] = [:]
        let siennes = categories.filter { $0.genre == g && $0.nombre > 0 }
        for k in siennes.filter({ !$0.adulte }) + siennes.filter(\.adulte) {
            let cle = k.adulte ? "+18" : k.prefixe ?? ""
            let r = ou[cle] ?? regions.count
            if r == regions.count {
                ou[cle] = r
                regions.append(Region(id: cle, nom: k.adulte ? "Adultes" : k.prefixe ?? "Autres", rayons: []))
            }
            let rayon = k.adulte ? "+18|" : k.rayon
            let i = rangs[rayon] ?? regions[r].rayons.count
            if i == regions[r].rayons.count {
                rangs[rayon] = i
                regions[r].rayons.append(RayonVu(rayon: Rayon(id: rayon, prefixe: k.adulte ? "Adultes" : k.prefixe, nom: k.adulte ? "" : k.nomRayon), categories: []))
            }
            regions[r].rayons[i].categories.append(k)
            regions[r].rayons[i].rayon.nombres[g, default: 0] += k.nombre
        }
        return regions
    }
}

/// Un préfixe du fournisseur, montré ou non : de quoi choisir ceux que l’on garde.
public struct Prefixe: Identifiable, Sendable, Equatable {
    /// « EU » ; vide pour les catégories qui n’en ont pas.
    public var id: String
    public var nom: String
    /// Contenus différents : une chaîne rangée dans trois catégories ne compte qu’une fois.
    public var nombre = 0
    /// Quelques pays, ou quelques catégories, pour le reconnaître.
    public var exemples: [String] = []
    public var images: [String] = []
}

extension Catalogue {
    /// Tous les préfixes d’un genre, dans l’ordre du fournisseur. Ce qui est réservé aux adultes n’y est pas : un réglage à part s’en occupe.
    /// Le pays de l’utilisateur passe en premier dans les exemples et les images : « EU », c’est là que se trouve la France.
    public func prefixes(_ g: Genre, region: String?, langue: String?) -> [Prefixe] {
        var l: [Prefixe] = []
        // Où va chaque catégorie, et celles qui prêtent une image.
        var ou: [String: Int] = [:], vitrines: [[String]] = [], images: [String: String] = [:]
        for r in regions(g) where r.rayons.first?.categories.first?.adulte != true {
            let siens = Set(r.rayons.map(\.rayon).proches(region: region, langue: langue).map(\.id))
            let pays = r.rayons.filter { siens.contains($0.id) } + r.rayons.filter { !siens.contains($0.id) }
            let categories = pays.flatMap(\.categories)
            for k in categories { ou[k.id] = l.count }
            let noms = pays.count > 1 ? pays.map(\.nom) : categories.map { $0.court.isEmpty ? $0.nom : $0.court }
            l.append(Prefixe(id: r.id, nom: r.nom, exemples: Array(noms.prefix(6))))
            vitrines.append(categories.prefix(6).map(\.id))
        }
        let montrees = Set(vitrines.joined())
        func compter<T: Contenu>(_ contenus: [T], _ image: (T) -> String?) {
            for x in contenus {
                var vus: [Int] = []
                for k in x.categories {
                    guard let i = ou[k] else { continue }
                    if !vus.contains(i) { vus.append(i); l[i].nombre += 1 }
                    if montrees.contains(k), images[k] == nil { images[k] = image(x) }
                }
            }
        }
        switch g {
        case .direct: compter(chaines, \.logo)
        case .films: compter(films, \.affiche)
        case .series: compter(series, \.affiche)
        }
        for i in l.indices { for u in vitrines[i].compactMap({ images[$0] }) where !l[i].images.contains(u) { l[i].images.append(u) } }
        return l
    }
}

extension [Region] {
    public var rayons: [RayonVu] { flatMap(\.rayons) }

    /// Le rayon ouvert d’office : celui que l’on a choisi, sinon celui des réglages de l’iPhone, sinon le premier.
    public func maison(choisi: String?, region: String?, langue: String?) -> RayonVu? {
        let tous = rayons
        if let choisi, let r = tous.first(where: { $0.id == choisi }) { return r }
        let siens = Set(tous.map(\.rayon).proches(region: region, langue: langue).map(\.id))
        return tous.filter { siens.contains($0.id) }.max { $0.rayon.nombre < $1.rayon.nombre } ?? tous.first
    }
}

/// Cherche une catégorie par son nom ou son pays. « maroc » trouve « Morocco » : le nom affiché reste celui du fournisseur,
/// seule la recherche comprend aussi la langue de l’iPhone.
public struct ChercheurDeCategories: Sendable {
    /// Mots d’un pays dans la langue de l’iPhone, et ce que les fournisseurs écrivent.
    private let pays: [(mots: [String], ecrits: [String])]

    public init(langue: Locale = .current) {
        let anglais = Locale(identifier: "en")
        func mots(_ s: String) -> [String] { plat(s).split(separator: " ").map(String.init) }
        let codes = ["GB": ["uk"], "US": ["usa"]]
        pays = [(["angleterre", "england", "inglaterra"], ["uk"])] + Locale.Region.isoRegions.compactMap { r in
            guard r.identifier.count == 2, let ici = langue.localizedString(forRegionCode: r.identifier), let la = anglais.localizedString(forRegionCode: r.identifier) else { return nil }
            // « United Arab Emirates » se reconnaît à « emirates » : le plus long mot, le dernier à égalité.
            let long = mots(la).reduce("") { $1.count >= $0.count ? $1 : $0 }
            return (mots(ici), [long] + (codes[r.identifier] ?? []))
        }
    }

    public func chercher(_ saisie: String, dans l: [Categorie], limite: Int = 200) -> [Categorie] {
        let voulus = plat(saisie).split(separator: " ").map { m -> (String, [String]) in
            let m = String(m)
            return (m, m.count < 3 ? [] : pays.filter { $0.mots.contains { $0.hasPrefix(m) } }.flatMap(\.ecrits))
        }
        guard !voulus.isEmpty else { return [] }
        var r: [Categorie] = []
        for k in l {
            let nom = plat("\(k.prefixe ?? "") \(k.nomRayon) \(k.court) \(k.nom)")
            let mots = Set(nom.split(separator: " ").map(String.init))
            let oui = voulus.allSatisfy { m, ecrits in
                nom.contains(m) || ecrits.contains { e in
                    // « uk » est un mot entier ; « Turk » commence « Turkey ».
                    e.count < 4 ? mots.contains(e) : nom.contains(e) || mots.contains { $0.count > 3 && e.hasPrefix($0) }
                }
            }
            if oui { r.append(k) }
            if r.count == limite { break }
        }
        return r
    }
}
