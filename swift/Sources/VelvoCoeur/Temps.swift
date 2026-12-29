import Foundation

// Heures, durées et nombres à la française. Espaces insécables : une heure ne se coupe jamais en fin de ligne.
private let espace = "\u{a0}"
private func deux(_ n: Int) -> String { n < 10 ? "0\(n)" : String(n) }
private let jours = ["Dimanche", "Lundi", "Mardi", "Mercredi", "Jeudi", "Vendredi", "Samedi"]
private let mois = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]

public enum Temps {
    /// « 20:47 », comme l’horloge de l’iPhone : « 2 h 45 » à côté d’une barre se lirait comme une durée.
    public static func heure(_ d: Date, _ c: Calendar = .current) -> String { "\(deux(c.component(.hour, from: d))):\(deux(c.component(.minute, from: d)))" }

    /// « 2 h 14 », « 52 min », à partir de secondes.
    public static func duree(_ s: Double) -> String {
        let m = max(1, Int((s / 60).rounded()))
        if m < 60 { return "\(m)\(espace)min" }
        return "\(m / 60)\(espace)h" + (m % 60 > 0 ? espace + deux(m % 60) : "")
    }

    public static func reste(_ position: Double, _ total: Double) -> String { "reste \(duree(total - position))" }

    /// « 8 248 »
    public static func nombre(_ n: Int) -> String {
        var s = ""
        for (i, c) in String(n).reversed().enumerated() { s = (i > 0 && i % 3 == 0 ? "\(c)\u{202f}" : "\(c)") + s }
        return s
    }

    /// « 1,4 Go », « 320 Mo »
    public static func octets(_ n: Int64) -> String {
        let x = Double(n)
        if x < 1e9 { return "\(Int((x / 1e6).rounded()))\(espace)Mo" }
        return (x < 1e10 ? String(format: "%.1f", x / 1e9).replacingOccurrences(of: ".", with: ",") : String(Int((x / 1e9).rounded()))) + "\(espace)Go"
    }

    /// « 1:01:15 »
    public static func minutage(_ secondes: Double) -> String {
        guard secondes.isFinite else { return "0:00" }
        let s = Int(abs(secondes)), h = s / 3600, m = s / 60 % 60
        return (secondes < 0 ? "-" : "") + (h > 0 ? "\(h):\(deux(m))" : "\(m)") + ":\(deux(s % 60))"
    }

    /// « 14 mars 2027 »
    public static func date(_ d: Date, _ c: Calendar = .current) -> String {
        let j = c.dateComponents([.day, .month, .year], from: d)
        return "\(j.day == 1 ? "1er" : String(j.day ?? 0)) \(mois[(j.month ?? 1) - 1]) \(j.year ?? 0)"
    }

    /// « Aujourd’hui », « Demain », « Vendredi 1er janvier »
    public static func jour(_ d: Date, maintenant: Date = Date(), _ c: Calendar = .current) -> String {
        switch c.dateComponents([.day], from: c.startOfDay(for: maintenant), to: c.startOfDay(for: d)).day {
        case 0: return "Aujourd’hui"
        case 1: return "Demain"
        case -1: return "Hier"
        default:
            let j = c.dateComponents([.day, .month, .weekday], from: d)
            return "\(jours[(j.weekday ?? 1) - 1]) \(j.day == 1 ? "1er" : String(j.day ?? 0)) \(mois[(j.month ?? 1) - 1])"
        }
    }

    /// « En ce moment, jusqu’à 22:50 », « Ce soir à 21:10 », « Demain à 20:50 »
    public static func quand(_ debut: Date, _ fin: Date, maintenant: Date = Date(), _ c: Calendar = .current) -> String {
        if debut <= maintenant, fin > maintenant { return "En ce moment, jusqu’à \(heure(fin, c))" }
        let h = c.component(.hour, from: debut)
        if h < 5, debut > maintenant, debut.timeIntervalSince(maintenant) < 12 * 3600 { return "Cette nuit à \(heure(debut, c))" }
        let j = jour(debut, maintenant: maintenant, c)
        return "\(j == "Aujourd’hui" && h >= 18 ? "Ce soir" : j) à \(heure(debut, c))"
    }
}
