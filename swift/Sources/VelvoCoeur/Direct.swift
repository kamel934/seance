import Foundation

/// Le groupe de chaînes affiché.
public enum Groupe: Codable, Hashable, Sendable { case favoris, toutes, categorie(String) }

extension [Chaine] {
    /// Les favorites gardent l’ordre choisi, les autres groupes celui du fournisseur.
    public func du(_ groupe: Groupe, favorites: [String]) -> [Chaine] {
        switch groupe {
        case .toutes: return self
        case let .categorie(id): return filter { $0.categories.contains(id) }
        case .favoris:
            let parId = Dictionary(map { ($0.id, $0) }) { a, _ in a }
            return favorites.compactMap { parId[$0] }
        }
    }

    /// Chaîne suivante (1) ou précédente (-1) ; après la dernière, on revient à la première.
    public func voisine(de id: String, _ pas: Int) -> Chaine? {
        guard let i = firstIndex(where: { $0.id == id }) else { return first }
        return self[(i + pas + count) % count]
    }
}

/// Une case de la grille : `programme` absent, c’est un trou dans le guide.
public struct Case: Sendable, Equatable, Identifiable {
    public var programme: Programme?
    public var debut: Date
    public var fin: Date
    public var id: Date { debut }
}

/// Début du guide : la demi-heure en cours.
public func demiHeure(_ t: Date) -> Date { Date(timeIntervalSince1970: (t.timeIntervalSince1970 / 1800).rounded(.down) * 1800) }

/// Découpe une ligne du guide entre deux heures ; les cases se suivent sans jamais se superposer.
public func decouper(_ programmes: [Programme], de: Date, a: Date) -> [Case] {
    var cases: [Case] = []
    var t = de
    for (i, p) in programmes.enumerated() {
        let debut = max(p.debut, t)
        var fin = min(p.fin, a)
        // Quand deux programmes se chevauchent, c’est le début du suivant qui fait foi.
        if i + 1 < programmes.count, programmes[i + 1].debut > p.debut { fin = min(fin, programmes[i + 1].debut) }
        if fin <= debut { continue }
        if debut.timeIntervalSince(t) >= 60 { cases.append(Case(debut: t, fin: debut)) }
        cases.append(Case(programme: p, debut: debut, fin: fin))
        t = fin
        if t >= a { break }
    }
    return cases.isEmpty ? [Case(debut: de, fin: a)] : cases
}

extension [Programme] {
    public func enCours(_ t: Date) -> Programme? { last { $0.debut <= t && $0.fin > t } }
    public func suivant(_ t: Date) -> Programme? { first { $0.debut > t } }
}
