import Foundation
import Testing
@testable import VelvoCoeur

/// Une journée à l’heure de Paris en hiver ; au-delà de 24 h, c’est le lendemain.
private let calendrier: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(secondsFromGMT: 3600) ?? .current
    return c
}()
private func a(_ h: Int, _ m: Int = 0) -> Date { calendrier.startOfDay(for: Date(timeIntervalSince1970: 1_798_540_000)).addingTimeInterval(Double(h * 60 + m) * 60) }

@Test func lHeureSEcritCommeLHorlogeDeLIPhone() {
    #expect(Temps.heure(a(2, 45), calendrier) == "02:45")
    #expect(Temps.heure(a(21), calendrier) == "21:00")
    #expect(Temps.quand(a(20, 50), a(22, 50), maintenant: a(21), calendrier) == "En ce moment, jusqu’à 22:50")
    #expect(Temps.quand(a(21, 10), a(23), maintenant: a(18), calendrier) == "Ce soir à 21:10")
    #expect(Temps.quand(a(24, 30), a(26), maintenant: a(22), calendrier) == "Cette nuit à 00:30")
    #expect(Temps.quand(a(44, 50), a(46), maintenant: a(22), calendrier) == "Demain à 20:50")
}

@Test func uneDureeNeSeConfondPasAvecUneHeure() {
    #expect(Temps.duree(134 * 60) == "2\u{a0}h\u{a0}14")
    #expect(Temps.duree(52 * 60) == "52\u{a0}min")
    #expect(Temps.minutage(3675) == "1:01:15")
}
