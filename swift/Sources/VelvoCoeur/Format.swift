import Foundation

/// Comment l’image se pose à sa place. Entière ou remplie, elle garde ses proportions ; les autres les lui imposent, pour une chaîne mal envoyée.
public enum Format: String, Codable, CaseIterable, Sendable {
    case entiere, remplir, etirer, large = "16:9", carre = "4:3"

    public var nom: String {
        switch self {
        case .entiere: "Entière"
        case .remplir: "Remplir"
        case .etirer: "Étirer"
        case .large, .carre: rawValue
        }
    }

    /// Les proportions imposées à l’image ; `nil` : les siennes.
    public func proportions(dans place: CGSize) -> CGSize? {
        switch self {
        case .entiere, .remplir: nil
        case .etirer: place
        case .large: CGSize(width: 16, height: 9)
        case .carre: CGSize(width: 4, height: 3)
        }
    }
}
