import SwiftUI

/// Couleurs, lettres et mesures de l’appli.
enum Teinte {
    static let fond = Color(red: 0.078, green: 0.086, blue: 0.106)
    /// Texte posé sur un bouton blanc.
    static let encre = Color(red: 0.063, green: 0.067, blue: 0.086)
    static let secondaire = Color.white.opacity(0.72)
    static let surface = Color.white.opacity(0.12)
    /// Réservé au direct.
    static let rouge = Color(red: 1, green: 0.27, blue: 0.227)
    static let rougeTexte = Color(red: 1, green: 0.55, blue: 0.51)
    static let etoile = Color(red: 1, green: 0.824, blue: 0.369)

    private static let sansImage: [Color] = [(61, 42, 82), (31, 61, 74), (74, 47, 34), (35, 65, 47), (74, 36, 56), (42, 53, 96), (74, 61, 28), (35, 68, 72), (70, 39, 42), (51, 51, 63)]
        .map { Color(red: $0.0 / 255, green: $0.1 / 255, blue: $0.2 / 255) }
    /// Couleur stable d’un titre sans affiche.
    static func de(_ cle: String) -> Color { sansImage[Int(cle.utf16.reduce(UInt32(0)) { $0 &* 31 &+ UInt32($1) } % UInt32(sansImage.count))] }
}

let marge: CGFloat = 20

extension Font {
    enum Gras: String { case normal = "Regular", moyen = "Medium", demi = "SemiBold", gras = "Bold" }
    /// Instrument Sans, qui grandit avec la taille de texte choisie dans les réglages de l’iPhone.
    static func velvo(_ taille: CGFloat, _ gras: Gras = .normal) -> Font { .custom("InstrumentSans-\(gras.rawValue)", size: taille, relativeTo: .body) }
}

/// Le bouton blanc des actions principales.
struct BoutonPlein: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.velvo(18, .demi)).foregroundStyle(Teinte.encre).lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 54).background(.white, in: .capsule)
            .scaleEffect(c.isPressed ? 0.97 : 1).animation(.snappy(duration: 0.2), value: c.isPressed)
    }
}

/// Une carte qui s’enfonce sous le doigt.
struct Appui: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.contentShape(.rect).scaleEffect(c.isPressed ? 0.96 : 1).opacity(c.isPressed ? 0.85 : 1).animation(.snappy(duration: 0.2), value: c.isPressed)
    }
}

struct BoutonRond: View {
    let icone: String, nom: String
    var taille: CGFloat = 44
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: icone).font(.system(size: taille * 0.42, weight: .medium)).frame(width: taille, height: taille).contentShape(.circle) }
            .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel(nom)
    }
}
