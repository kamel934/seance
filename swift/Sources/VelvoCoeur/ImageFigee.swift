import Foundation

/// Il arrive au lecteur de l’iPhone de garder la même image alors que le son continue, sans rien en dire. Seul son compte d’images par seconde le trahit : il tombe à zéro.
public struct ImageFigee: Sendable {
    /// Rattacher l’image à l’écran ne se voit pas. Si cela ne suffit pas, repartir du même endroit débloque le lecteur.
    public enum Remede: Sendable { case rattacher, repartir }

    /// Plus long qu’un à-coup, en secondes ; et assez de film passé pour que ce ne soit pas une lecture restée sur place, qui repart à peine.
    private static let attente = 3.0, film = 2.5
    private var position = -Double.infinity
    private var depuis: (le: Date, position: Double)?
    /// Il a déjà compté des images de cette vidéo : un zéro veut alors dire quelque chose.
    private var compte = false
    /// Les bonnes secondes à la suite.
    private var bonnes = 0
    public private(set) var secours = 0

    public init() {}

    /// À chaque seconde de lecture : où elle en est, et combien d’images viennent de passer. Rend ce qu’il faut tenter, si l’image est figée.
    public mutating func regarder(position p: Double, images: Double, le t: Date) -> Remede? {
        let avance = p > position
        position = p
        if images > 0 {
            (compte, bonnes, depuis) = (true, bonnes + 1, nil)
            // Une minute sans souci : le prochain blocage sera une autre histoire.
            if bonnes >= 60 { secours = 0 }
            return nil
        }
        bonnes = 0
        // Rien n’avance : la vidéo attend seulement la suite.
        guard avance else {
            depuis = nil
            return nil
        }
        let debut = depuis ?? (t, p)
        depuis = debut
        guard t.timeIntervalSince(debut.le) >= Self.attente, p - debut.position >= Self.film, secours < (compte ? 3 : 1) else { return nil }
        (secours, depuis) = (secours + 1, nil)
        return secours == 1 ? .rattacher : .repartir
    }

    /// L’image est cachée, ou sur un autre écran : ce que l’on a vu jusque-là ne compte plus.
    public mutating func oublier() { depuis = nil }
}
