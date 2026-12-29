import SwiftUI

/// Couleurs, lettres et mesures de l’appli.
enum Teinte {
    static let fond = Color(red: 0.078, green: 0.086, blue: 0.106)
    /// Texte posé sur un bouton blanc.
    static let encre = Color(red: 0.063, green: 0.067, blue: 0.086)
    static let secondaire = Color.white.opacity(0.72)
    static let surface = Color.white.opacity(0.12)
    /// Un bloc posé sur le fond : le pays ouvert.
    static let bloc = Color(red: 0.122, green: 0.133, blue: 0.169)
    /// La vidéo rangée en bas, au-dessus des pages.
    static let barre = Color(red: 0.165, green: 0.18, blue: 0.225)
    /// Le direct, et les cœurs.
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
    var hauteur: CGFloat = 54
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.velvo(hauteur < 50 ? 16 : 18, .demi)).foregroundStyle(Teinte.encre).lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: hauteur).background(.white, in: .capsule)
            .scaleEffect(c.isPressed ? 0.97 : 1).animation(.snappy(duration: 0.2), value: c.isPressed)
    }
}

/// Une carte qui s’enfonce sous le doigt.
struct Appui: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.contentShape(.rect).scaleEffect(c.isPressed ? 0.96 : 1).opacity(c.isPressed ? 0.85 : 1).animation(.snappy(duration: 0.2), value: c.isPressed)
    }
}

extension View {
    /// Un symbole qui change dès que le doigt le touche, avec un rebond et une petite vibration.
    /// Ils suivent le doigt, pas l’état : une ligne recyclée pendant le défilement change d’état sans que l’on y ait touché.
    func reagir(_ touches: Int) -> some View { modifier(Reaction(touches: touches)) }
}

/// Le rebond n’est qu’un changement de taille : `symbolEffect` prépare ses calculs graphiques au premier appui, et tout l’écran l’attend.
private struct Reaction: ViewModifier {
    let touches: Int
    @Environment(\.accessibilityReduceMotion) private var calme
    func body(content: Content) -> some View {
        content.transaction { $0.animation = nil }
            .phaseAnimator([1, calme ? 1 : 1.28] as [CGFloat], trigger: touches) { v, taille in v.scaleEffect(taille) } animation: { $0 > 1 ? .easeOut(duration: 0.1) : .spring(duration: 0.4, bounce: 0.5) }
            .sensoryFeedback(.impact(weight: .light), trigger: touches)
    }
}

/// Le cœur ou l’épingle, au bout d’une ligne.
struct Marque: View {
    let symbole: String, la: Bool, nom: String
    var teinte = Teinte.rouge
    var taille: CGFloat = 19
    let basculer: () -> Void
    @State private var touches = 0
    var body: some View {
        Button {
            touches += 1
            withAnimation(.snappy) { basculer() }
        } label: {
            Image(systemName: la ? symbole + ".fill" : symbole).font(.system(size: taille, weight: .medium)).foregroundStyle(la ? teinte : .white.opacity(0.42)).reagir(touches)
                .frame(width: 44).frame(maxHeight: .infinity).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(nom)
    }
}

/// Une petite mention : « 4K », « VF », « Nouveau ».
struct Etiquette: View {
    let texte: String
    var pleine = false
    var body: some View {
        Text(texte).font(.velvo(13, .demi)).foregroundStyle(pleine ? Teinte.encre : .white.opacity(0.85))
            .padding(.horizontal, 6).padding(.vertical, 1.5)
            .background(pleine ? .white : .white.opacity(0.14), in: .rect(cornerRadius: 5))
            .fixedSize()
    }
}

/// Ce qui est déjà passé, d’un programme ou d’un film.
struct BarreAvancee: View {
    let part: Double
    var couleur = Color.white
    var epaisseur: CGFloat = 3
    var body: some View {
        GeometryReader { g in
            Capsule().fill(.white.opacity(0.2)).overlay(alignment: .leading) { Capsule().fill(couleur).frame(width: max(3, g.size.width * min(1, max(0, part)))) }
        }
        .frame(height: epaisseur).accessibilityHidden(true)
    }
}

/// Ce que l’on montre quand il n’y a rien : pourquoi, et quoi faire.
struct Rien: View {
    let icone: String, titre: String, detail: String
    var bouton: (nom: String, action: () -> Void)?
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icone).font(.system(size: 38, weight: .light)).foregroundStyle(Teinte.secondaire).padding(.bottom, 4)
            Text(titre).font(.velvo(21, .demi)).multilineTextAlignment(.center)
            Text(detail).font(.velvo(16)).foregroundStyle(Teinte.secondaire).multilineTextAlignment(.center)
            if let bouton { Button(bouton.nom, action: bouton.action).buttonStyle(BoutonPlein()).frame(maxWidth: 260).padding(.top, 10) }
        }
        .padding(.horizontal, 36).frame(maxWidth: .infinity)
    }
}

extension Glass {
    /// Posé sur une vidéo : assez sombre pour qu’une icône blanche se lise même devant un ciel clair.
    static var surImage: Glass { .regular.tint(.black.opacity(0.42)).interactive() }
}

/// Ce qui passe sous l’heure et la batterie s’efface en douceur.
struct VoileHeure: View {
    var body: some View {
        Color.clear.frame(height: 24)
            .background {
                Rectangle().fill(.ultraThinMaterial).overlay { Teinte.fond.opacity(0.55) }
                    .mask { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.62), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                    .ignoresSafeArea(edges: .top)
            }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BoutonRond: View {
    let icone: String, nom: String
    var taille: CGFloat = 44
    var surImage = false
    /// Ce qu’il règle est en place : il reste blanc.
    var actif = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { IconeRonde(icone: icone, taille: taille, actif: actif) }.rond(surImage: surImage, actif: actif)
            .accessibilityLabel(nom).accessibilityAddTraits(actif ? .isSelected : [])
    }
}

/// L’icône d’un bouton rond, ou d’un menu qui lui ressemble.
struct IconeRonde: View {
    let icone: String
    var taille: CGFloat = 44
    var actif = false
    var body: some View { Image(systemName: icone).font(.system(size: taille * 0.42, weight: .medium)).foregroundStyle(actif ? Teinte.encre : .white).frame(width: taille, height: taille).contentShape(.circle) }
}

extension View {
    /// Le rond de verre autour d’une `IconeRonde`.
    func rond(surImage: Bool = false, actif: Bool = false) -> some View {
        buttonStyle(.plain).glassEffect(surImage ? .surImage : .regular.tint(.white.opacity(actif ? 1 : 0.08)).interactive(), in: .circle)
    }
}
