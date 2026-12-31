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

    /// De combien agrandir, en largeur et en hauteur, une image posée entière à sa place pour lui donner ce format. D’elle, seules les proportions comptent.
    public func echelle(image: CGSize, place: CGSize) -> CGSize {
        guard min(image.width, image.height, place.width, place.height) > 0 else { return CGSize(width: 1, height: 1) }
        let posee = image.posee(dans: place)
        // Au point près, il resterait parfois un filet noir au bord : pour tout couvrir, elle déborde un rien.
        let bord: CGFloat = self == .remplir || self == .etirer ? 2 : 0
        let cible = CGSize(width: place.width + bord, height: place.height + bord)
        guard let voulue = proportions(dans: cible)?.posee(dans: cible) else {
            let k = self == .remplir ? max(cible.width / posee.width, cible.height / posee.height) : 1
            return CGSize(width: k, height: k)
        }
        return CGSize(width: voulue.width / posee.width, height: voulue.height / posee.height)
    }
}

private extension CGSize {
    /// La plus grande de cette forme qui tienne entière à cette place.
    func posee(dans p: CGSize) -> CGSize {
        let k = min(p.width / width, p.height / height)
        return CGSize(width: width * k, height: height * k)
    }
}
