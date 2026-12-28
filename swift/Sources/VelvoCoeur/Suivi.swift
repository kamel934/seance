import Foundation

/// Une série suivie : quels épisodes sont arrivés depuis la dernière fois ?
public struct Suivi: Codable, Sendable, Equatable {
    /// « saison:numéro » des épisodes déjà connus.
    public var connus: [String] = []
    public var nouveaux: [String] = []
    /// Dernier ajout annoncé par le fournisseur quand on a regardé.
    public var ajout: Double
    /// Quand on a regardé.
    public var lu: Date
    /// Quand les derniers nouveaux sont arrivés.
    public var depuis: Date?

    /// Passé deux semaines, un épisode n’est plus une nouvelle.
    private func perime(_ t: Date) -> Bool { t.timeIntervalSince(depuis ?? .distantPast) > 14 * 86_400 }

    /// Compare avec ce qu’on connaissait. La première fois, rien n’est nouveau.
    public static func comparer(_ avant: Suivi?, _ episodes: [any Numerote], ajout: Double, maintenant: Date) -> Suivi {
        var cles: [String] = []
        for e in episodes { let c = "\(e.saison):\(e.numero)"; if !cles.contains(c) { cles.append(c) } }
        if cles.isEmpty { return Suivi(connus: avant?.connus ?? [], nouveaux: avant?.nouveaux ?? [], ajout: ajout, lu: maintenant, depuis: avant?.depuis) }
        let connus = Set((avant?.connus ?? []) + (avant?.perime(maintenant) == true ? avant?.nouveaux ?? [] : []))
        let reste = cles.filter(connus.contains)
        // Plus rien en commun : la série a été renumérotée, pas prolongée d’un coup.
        guard let avant, !reste.isEmpty else { return Suivi(connus: cles, ajout: ajout, lu: maintenant) }
        let nouveaux = cles.filter { !connus.contains($0) }
        let arrivee = nouveaux.contains { !avant.nouveaux.contains($0) }
        return Suivi(connus: reste, nouveaux: nouveaux, ajout: ajout, lu: maintenant, depuis: nouveaux.isEmpty ? nil : arrivee ? maintenant : avant.depuis)
    }

    /// Ce qu’il reste d’inédit : un épisode commencé ou vu n’est plus une nouvelle.
    public func inedits(serie: String, _ avancements: Avancements, maintenant: Date) -> [(saison: Int, numero: Int)] {
        if perime(maintenant) { return [] }
        return nouveaux.filter { c in
            guard let a = avancements["serie:\(serie):\(c)"] else { return true }
            return !a.vu && a.position == 0
        }.map { c in
            let n = c.split(separator: ":").compactMap { Int($0) }
            return (n.first ?? 0, n.last ?? 0)
        }.sorted { ($0.saison, $0.numero) < ($1.saison, $1.numero) }
    }
}

public func direInedits(_ l: [(saison: Int, numero: Int)]) -> String { l.count == 1 ? "S\(l[0].saison) É\(l[0].numero)" : "\(l.count) épisodes" }

/// Séries de Ma liste (« serie:ID »), et celles que l’on regarde.
public func seriesSuivies(maListe: [String], _ avancements: Avancements) -> [String] {
    var ids = maListe.filter { $0.hasPrefix("serie:") }.map { String($0.dropFirst(6)) }
    for a in avancements.values.filter({ $0.repere.genre == .episode }).sorted(by: { $0.date > $1.date }) where !ids.contains(a.repere.id) { ids.append(a.repere.id) }
    return ids
}
