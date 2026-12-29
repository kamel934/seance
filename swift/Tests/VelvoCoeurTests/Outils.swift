import Foundation
import Testing
@testable import VelvoCoeur

func reference<T: Decodable>(_ nom: String, _ type: T.Type) throws -> T {
    let url = try #require(Bundle.module.url(forResource: nom, withExtension: "json", subdirectory: "References"))
    return try JSONDecoder().decode(type, from: Data(contentsOf: url))
}

/// Compare une longue liste et ne montre que les premiers écarts.
func comparer(_ ecarts: [String], sur total: Int, _ quoi: String) {
    #expect(total > 100, "trop peu de cas pour \(quoi)")
    #expect(ecarts.isEmpty, "\(quoi) : \(ecarts.count) écarts sur \(total)\n\(ecarts.prefix(25).joined(separator: "\n"))")
}

/// Un hasard qui se répète à l’identique d’un essai à l’autre.
struct Hasard: RandomNumberGenerator {
    var etat: UInt64 = 0x9E37_79B9_7F4A_7C15
    mutating func next() -> UInt64 {
        etat ^= etat << 13
        etat ^= etat >> 7
        etat ^= etat << 17
        return etat
    }
}
