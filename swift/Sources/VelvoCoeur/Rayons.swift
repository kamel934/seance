import Foundation

// Le rangement des catégories, déduit des noms eux-mêmes : aucun pays ni aucun fournisseur n’est écrit ici.
// « EU | FRANCE CINEMA » : le préfixe « EU », le rayon « France », la catégorie « Cinema ».

public struct Rayon: Identifiable, Sendable, Hashable, Codable {
    /// « EU|france », « FR| »
    public var id: String
    /// Tel que le fournisseur l’écrit : « EU », « FR », « 24/7 ».
    public var prefixe: String?
    /// « France » ; vide quand le préfixe n’est pas subdivisé.
    public var nom: String
    /// Contenus par genre.
    public var nombres: [Genre: Int] = [:]
    public var nombre: Int { nombres.values.reduce(0, +) }
    /// « EU France », « FR »
    public var titre: String { [prefixe, nom.isEmpty ? nil : nom].compactMap { $0 }.joined(separator: " ").siVide("Sans préfixe") }
}

private extension String { func siVide(_ x: String) -> String { isEmpty ? x : self } }

private let entreCrochets = Motif(#"^\s*[|\[({«<]\s*([^|\])}»>]{1,14}?)\s*[|\])}»>]\s*[-–:|]?\s*(.*)$"#)
private let avantBarre = Motif(#"^\s*([^|:\[\](){}]{1,14}?)\s*[|:]\s*(.*)$"#)
private let avantTiret = Motif(#"^\s*(\p{Lu}[\p{Lu}\d+/]{1,5})\s+[-–—]+\s+(.+)$"#)

/// Le préfixe commun que les fournisseurs collent devant leurs catégories, et le reste.
func separerPrefixe(_ brut: String) -> (prefixe: String?, reste: String) {
    let s = brut.replacingOccurrences(of: "\u{a0}", with: " ").rogne
    for m in [entreCrochets, avantBarre, avantTiret] {
        guard let t = m.premier(s), let p = t[1]?.rogne, !p.isEmpty else { continue }
        return (p.uppercased(), (t[2] ?? "").rogne)
    }
    return (nil, s)
}

/// Une catégorie située : son rayon, et son nom dans ce rayon.
struct Place {
    let prefixe: String?
    var rayon: String
    var nomRayon: String
    let complet: String
    var court: String
}

private let bords = CharacterSet(charactersIn: "|/-–—:&+ ").union(.whitespaces)

/// Situe toutes les catégories d’un genre. Un préfixe très fourni est subdivisé si ses noms commencent souvent par le même mot.
func situerCategories(_ noms: [String]) -> [Place] {
    let lus = noms.map(separerPrefixe)
    func tete(_ s: String) -> String { s.split(separator: " ").first.map { plat(String($0)) } ?? "" }
    var parPrefixe: [String: [Int]] = [:]
    for (i, l) in lus.enumerated() { parPrefixe[l.prefixe ?? "", default: []].append(i) }
    var places = lus.map { l in Place(prefixe: l.prefixe, rayon: "\(l.prefixe ?? "")|", nomRayon: "", complet: l.reste, court: l.reste) }
    for l in parPrefixe.values where l.count > 15 {
        var tetes: [String: Int] = [:]
        for i in l { let t = tete(lus[i].reste); if !t.isEmpty { tetes[t, default: 0] += 1 } }
        let partagees = l.filter { tetes[tete(lus[$0].reste)] ?? 0 > 1 }.count
        guard Double(partagees) >= 0.6 * Double(l.count) else { continue }
        for i in l {
            let t = tete(lus[i].reste)
            if t.isEmpty { continue }
            let seul = tetes[t] == 1
            let mots = lus[i].reste.split(separator: " ", maxSplits: 1).map(String.init)
            places[i].rayon += seul ? plat(lus[i].reste) : t
            places[i].nomRayon = nommer(seul ? lus[i].reste : mots[0])
            let suite = (mots.count > 1 ? mots[1] : "").trimmingCharacters(in: bords)
            places[i].court = seul || suite.isEmpty ? lus[i].reste : mots[1].rogne
        }
    }
    return places
}

/// « FRANCE » se lit « France », mais « UK », « USA » et « UEFA » gardent leurs capitales.
func nommer(_ s: String) -> String { mettreEnForme(s) }

extension Catalogue {
    /// Les rayons présents, dans l’ordre du fournisseur. Ceux pour adultes n’y sont pas.
    public var rayons: [Rayon] {
        var places: [String: Int] = [:]
        var l: [Rayon] = []
        for k in categories where !k.adulte {
            let i = places[k.rayon] ?? l.count
            if i == l.count {
                places[k.rayon] = i
                l.append(Rayon(id: k.rayon, prefixe: k.prefixe, nom: k.nomRayon))
            }
            l[i].nombres[k.genre, default: 0] += k.nombre
        }
        return l
    }

    /// Ne garde que les rayons choisis. Un genre où aucun n’existe reste entier : choisir des chaînes ne vide pas les films.
    public func filtre(rayons: Set<String>, masquees: Set<String> = [], adultes: Bool) -> Catalogue {
        var c = self
        let concernes = Set(categories.filter { !$0.adulte && rayons.contains($0.rayon) }.map(\.genre))
        c.categories = categories.filter { (adultes || !$0.adulte) && !masquees.contains($0.id) && (!concernes.contains($0.genre) || rayons.contains($0.rayon) || $0.adulte) }
        if concernes.isEmpty, adultes, masquees.isEmpty { return c }
        let visibles = Set(c.categories.map(\.id))
        func garder<T: Contenu>(_ l: [T], _ g: Genre) -> [T] {
            l.filter { x in (adultes || !x.adulte) && (x.categories.isEmpty ? !concernes.contains(g) : x.categories.contains(where: visibles.contains)) }
        }
        c.chaines = garder(chaines, .direct)
        c.films = garder(films, .films)
        c.series = garder(series, .series)
        return c
    }
}

extension [Rayon] {
    /// Les rayons qui correspondent aux réglages de l’iPhone, quel que soit le pays : proposés d’abord, jamais imposés.
    public func proches(region: String?, langue: String?) -> [Rayon] {
        let voulus = Set([region, langue].compactMap { $0.flatMap { lirePays($0.uppercased()) } })
        return filter { r in [r.nom.isEmpty ? r.prefixe : r.nom].compactMap { $0 }.contains { lirePays($0.uppercased()).map(voulus.contains) == true } }
    }
}

/// Le même calcul sur chaque élément, réparti sur tous les cœurs du processeur.
func enParallele<T: Sendable, R: Sendable>(_ l: [T], _ calcul: @Sendable (T) -> R) -> [R] {
    let paquet = 512
    guard l.count > paquet else { return l.map(calcul) }
    let lots = (l.count + paquet - 1) / paquet
    let sortie = UnsafeMutablePointer<[R]>.allocate(capacity: lots)
    sortie.initialize(repeating: [], count: lots)
    defer { sortie.deinitialize(count: lots); sortie.deallocate() }
    nonisolated(unsafe) let s = sortie
    DispatchQueue.concurrentPerform(iterations: lots) { n in
        // Les expressions régulières laissent des objets derrière elles : sans ce rangement, la mémoire gonfle.
        autoreleasepool { s[n] = l[(n * paquet)..<min((n + 1) * paquet, l.count)].map(calcul) }
    }
    return Array(UnsafeBufferPointer(start: sortie, count: lots).joined())
}
