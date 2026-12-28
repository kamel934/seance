import Foundation

// « Ce soir » : ce qui passe en soirée sur chaque chaîne, et les matchs du jour.

private func aHeure(_ t: Date, _ h: Int, _ m: Int = 0, _ c: Calendar) -> Date { c.date(bySettingHour: h, minute: m, second: 0, of: t) ?? t }
/// Avant quatre heures du matin, on est encore dans la soirée de la veille.
private func jourTele(_ t: Date, _ c: Calendar) -> Date { c.component(.hour, from: t) < 4 ? c.startOfDay(for: t).addingTimeInterval(-12 * 3600) : t }

/// Le grand programme de la soirée : le premier qui commence après 20 h 30 et dure assez longtemps.
public func programmeDuSoir(_ programmes: [Programme], maintenant: Date, _ c: Calendar = .current) -> Programme? {
    let jour = jourTele(maintenant, c)
    let creneau = aHeure(jour, 20, 30, c)...aHeure(jour, 23, 45, c)
    let soiree = programmes.filter { creneau.contains($0.debut) && $0.fin > maintenant }
    // À 20 h 30 passent encore la météo et la publicité : la vraie soirée est plus longue.
    return soiree.first { $0.duree >= 40 * 60 } ?? soiree.max { $0.duree < $1.duree }
}

public func ceSoir(_ chaines: [Chaine], _ guide: GuideTV, maintenant: Date, _ c: Calendar = .current) -> [Diffuse] {
    chaines.compactMap { ch in programmeDuSoir(guide[ch.id] ?? [], maintenant: maintenant, c).map { Diffuse(chaine: ch, programme: $0) } }
}

private let sport = Motif(#"\b(?:foot(?:ball)?|futsal|ligue [12]|ligue des (?:champions|nations)|ligue europa|champions league|europa league|premier league|liga|serie a|bundesliga|coupe d[eu]|can \d{4}|euro \d{4}|rugby|top 14|pro d2|six nations|basket(?:ball)?|nba|euroligue|handball|starligue|volley(?:ball)?|tennis|roland garros|wimbledon|atp|wta|formule 1|f1|motogp|grand prix|biathlon|ski|cyclisme|tour de france|boxe|mma|ufc|nfl|nhl|hockey|athletisme|natation|golf)\b"#)
/// Autour du match, mais pas le match.
private let autour = Motif(#"\b(?:resume|resumes|rediff(?:usion)?|replay|best of|magazine|le mag|debrief|avant match|apres match|zapping|retro|documentaire|journal|classique|meilleurs moments|highlights|studio)\b"#)
/// « Marseille – Lyon », « PSG / OM », « Lens vs Lille » : deux équipes, sans chiffre isolé.
private let duel = Motif(#"[\p{L}\d.)]\s+(?:[\-–—/]|vs?\.?|contre)\s+[\p{L}\d(]"#, sansCasse: true)
private let chaineSport = Motif(#"\b(?:sports?|foot|bein|eurosport|equipe|rmc sport|dazn|ligue 1|nba|golf|automoto|stade)\b"#)

public func estChaineDeSport(_ c: Chaine, _ categories: [String]) -> Bool { ([c.nom] + categories).contains { chaineSport.correspond(plat($0)) } }

public func estMatch(_ titre: String, surChaineDeSport: Bool) -> Bool {
    let t = plat(titre)
    if autour.correspond(t) { return false }
    // Ailleurs, « Bonnie – Clyde » serait un film : il faut aussi un mot du sport.
    return duel.correspond(titre) ? surChaineDeSport || sport.correspond(t) : surChaineDeSport && sport.correspond(t)
}

/// Matchs du jour, en cours ou à venir, par heure ; le même match sur deux chaînes n’apparaît qu’une fois.
public func matchsDuJour(_ chaines: [Chaine], _ guide: GuideTV, sport: (Chaine) -> Bool, maintenant: Date, _ c: Calendar = .current) -> [Diffuse] {
    let fin = aHeure(aHeure(jourTele(maintenant, c), 12, 0, c).addingTimeInterval(24 * 3600), 4, 0, c)
    var vus: Set<String> = []
    let tous = chaines.flatMap { ch in
        let deSport = sport(ch)
        return (guide[ch.id] ?? []).filter { $0.fin > maintenant && $0.debut < fin && $0.duree >= 40 * 60 && estMatch($0.titre, surChaineDeSport: deSport) }.map { Diffuse(chaine: ch, programme: $0) }
    }
    return trierStable(tous) { $0.programme.debut < $1.programme.debut }
        .filter { vus.insert("\(plat($0.programme.titre))@\(Int(($0.programme.debut.timeIntervalSince1970 / 900).rounded()))").inserted }
}
