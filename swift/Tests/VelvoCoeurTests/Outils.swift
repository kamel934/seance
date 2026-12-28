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
