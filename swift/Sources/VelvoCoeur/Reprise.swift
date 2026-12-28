import Foundation

// Où l’on s’est arrêté, et ce qu’il faut regarder ensuite. Positions et durées en secondes.

public struct Repere: Codable, Hashable, Sendable {
    public enum Genre: String, Codable, Sendable { case film, episode }
    public var genre: Genre
    /// Film ou série.
    public var id: String
    public var titre: String
    public var image: String?
    public var saison: Int?
    public var numero: Int?
    public var titreEpisode: String?

    public init(genre: Genre, id: String, titre: String, image: String? = nil, saison: Int? = nil, numero: Int? = nil, titreEpisode: String? = nil) {
        (self.genre, self.id, self.titre, self.image, self.saison, self.numero, self.titreEpisode) = (genre, id, titre, image, saison, numero, titreEpisode)
    }
    public var cle: String { genre == .film ? "film:\(id)" : "serie:\(id):\(saison ?? 0):\(numero ?? 0)" }
}

public struct Avancement: Codable, Hashable, Sendable, Identifiable {
    public var repere: Repere
    public var position: Double
    public var duree: Double
    public var date: Date
    public var vu: Bool
    public var id: String { repere.cle }
    public var progression: Double { duree > 0 ? min(1, position / duree) : 0 }
}

public typealias Avancements = [String: Avancement]

/// Terminé à 92 %, ou à moins de trois minutes de la fin : le reste est le générique.
public func estVu(_ position: Double, _ duree: Double) -> Bool { duree > 0 && (position / duree >= 0.92 || duree - position < min(180, duree / 3)) }

/// Un épisode que l’on peut ranger parmi les autres.
public protocol Numerote { var saison: Int { get } ; var numero: Int { get } }
extension EpisodeListe: Numerote {}
extension EpisodeFiche: Numerote {}

extension Avancements {
    /// Enregistre la position. `suivant` : l’épisode à proposer si celui-ci est terminé.
    public mutating func noter(_ r: Repere, _ position: Double, _ duree: Double, date: Date, suivant: Repere? = nil) {
        let vu = estVu(position, duree)
        // Ouvrir un instant un titre jamais commencé, ou déjà vu, n’y change rien.
        if position < 30, !vu, self[r.cle]?.vu ?? true { return }
        self[r.cle] = Avancement(repere: r, position: vu ? 0 : position, duree: duree, date: date, vu: vu)
        guard vu, let suivant else { return }
        // Toujours daté juste après celui-ci, pour rester l’épisode proposé pendant tout le générique.
        var s = self[suivant.cle].flatMap { $0.vu ? nil : $0 } ?? Avancement(repere: suivant, position: 0, duree: 0, date: date, vu: false)
        s.date = date.addingTimeInterval(0.001)
        self[suivant.cle] = s
    }

    /// Films et séries en cours, du plus récent au plus ancien.
    public var aReprendre: [Avancement] {
        var series: Set<String> = []
        return values.sorted { $0.date > $1.date }.filter { a in
            if a.repere.genre == .film { return !a.vu }
            return series.insert(a.repere.id).inserted && !a.vu
        }
    }

    /// L’épisode à lancer pour cette série ; `commence` : on a déjà regardé quelque chose.
    public func aVoir<E: Numerote>(_ episodes: [E], serie: String) -> (episode: E, position: Double, commence: Bool)? {
        guard let premier = episodes.first else { return nil }
        guard let dernier = values.filter({ $0.repere.genre == .episode && $0.repere.id == serie }).max(by: { $0.date < $1.date }),
              let i = episodes.firstIndex(where: { $0.saison == dernier.repere.saison && $0.numero == dernier.repere.numero }),
              !dernier.vu || i + 1 < episodes.count else { return (premier, 0, false) }
        return dernier.vu ? (episodes[i + 1], 0, true) : (episodes[i], dernier.position, true)
    }
}
