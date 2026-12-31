import Foundation
import Testing
@testable import VelvoCoeur

/// Ces mots sont déjà gardés sur l’iPhone : en changer un seul effacerait tous les réglages.
@Test func lesFormatsGardesSeRelisent() throws {
    let l = try JSONDecoder().decode([Format].self, from: Data(#"["entiere", "remplir", "etirer", "16:9", "4:3"]"#.utf8))
    #expect(l.map(\.nom) == ["Entière", "Remplir", "Étirer", "16:9", "4:3"])
}
