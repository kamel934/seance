import SwiftUI
import VelvoCoeur

/// Trois façons de ranger les catégories et ce qu’elles contiennent. Chaque genre a la sienne.
nonisolated enum Presentation: String, Codable, CaseIterable, Sendable {
    /// Une chose par ligne : la seule où l’on lit ce qui passe sur chaque chaîne d’un pays, d’un seul défilement.
    case liste
    /// Les catégories à gauche, ce que contient celle que l’on a choisie à droite.
    case colonnes
    /// Des logos et des affiches, au plus serré.
    case mosaique

    var nom: String { switch self { case .liste: "Liste"; case .colonnes: "Colonnes"; case .mosaique: "Mosaïque" } }
    var icone: String { switch self { case .liste: "list.bullet"; case .colonnes: "rectangle.lefthalf.inset.filled"; case .mosaique: "square.grid.3x3" } }

    func detail(_ g: Genre) -> String {
        switch self {
        case .liste: g == .direct ? "Une chaîne par ligne, avec ce qui passe et jusqu’à quelle heure." : "Un titre par ligne, avec son année, sa note et sa qualité."
        case .colonnes: "Les catégories restent à gauche : on passe de l’une à l’autre sans changer de page."
        case .mosaique: g == .direct ? "Seulement les logos et les noms : le plus de chaînes d’un coup d’œil." : "Seulement les affiches : le plus de titres d’un coup d’œil."
        }
    }
}

/// Combien mesure une case quand il y en a `n` par ligne.
func maille(_ place: CGFloat, _ n: Int, _ ecart: CGFloat) -> CGFloat { ((place - ecart * CGFloat(n - 1)) / CGFloat(n)).rounded(.down) }

nonisolated extension Array {
    /// Découpe en rangées de `n`.
    func paquets(_ n: Int) -> [[Element]] { stride(from: 0, to: count, by: n).map { Array(self[$0..<Swift.min($0 + n, count)]) } }
}

/// La première page d’un onglet, rangée comme on l’a choisi.
struct Rayonnages: View {
    let genre: Genre
    @Environment(Modele.self) private var modele
    var body: some View {
        if modele.prefs.presentation(genre) == .colonnes { Colonnes(genre: genre) } else { Annuaire(genre: genre) }
    }
}

/// Le bouton « Affichage » d’un onglet : sa présentation, et les groupes qu’il montre.
struct MenuAffichage: View {
    let genre: Genre
    /// Dans la barre du haut, iOS dessine lui-même le bouton.
    var dansLaBarre = false
    /// Appelé juste avant de changer : la catégorie que l’on regarde, pour y rester.
    var ici: () -> String? = { nil }
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    var body: some View {
        if dansLaBarre { Menu("Affichage", systemImage: icone) { choix }.menuOrder(.fixed) } else {
            Menu { choix } label: { IconeRonde(icone: icone, actif: choisis) }
                .menuOrder(.fixed).rond(actif: choisis).accessibilityLabel("Affichage").accessibilityAddTraits(choisis ? .isSelected : [])
        }
    }

    private let icone = "line.3.horizontal.decrease"
    /// On ne montre qu’une partie des groupes : le bouton reste blanc.
    private var choisis: Bool { !modele.gardes(genre).isEmpty }

    @ViewBuilder private var choix: some View {
        Picker("Présentation", selection: Binding { modele.prefs.presentation(genre) } set: { navigation.presenter(genre, en: $0, modele.prefs, depuis: ici()) }) {
            ForEach(Presentation.allCases, id: \.self) { Label($0.nom, systemImage: $0.icone).tag($0) }
        }
        if modele.genresAChoisir.contains(genre) {
            Button("Groupes affichés", systemImage: "checklist") { navigation.aller(.groupes(genre)) }
        }
    }
}

/// « EU France » : passer d’un pays à l’autre sans revenir en arrière.
struct MenuPays: View {
    let genre: Genre
    let pays: RayonVu?
    let choisir: (RayonVu) -> Void
    @Environment(Modele.self) private var modele

    var body: some View {
        let regions = modele.etalage.regions(genre), titre = pays?.nom ?? genre.nom
        if regions.rayons.count > 1 {
            Menu {
                ForEach(regions) { r in
                    if r.rayons.count == 1 { choix(r.rayons[0], r.nom) } else { Menu(r.nom) { ForEach(r.rayons) { choix($0, $0.nom) } } }
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let p = pays?.rayon, !p.nom.isEmpty, let x = p.prefixe { Text(x).font(.velvo(22, .gras)).foregroundStyle(.white.opacity(0.5)) }
                    Text(titre).font(.velvo(22, .gras)).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Teinte.secondaire)
                }
                .foregroundStyle(.white).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 220, alignment: .leading)
            }
            .menuOrder(.fixed).accessibilityLabel("\(titre), changer de pays")
        } else { Text(genre.nom).font(.velvo(22, .gras)).lineLimit(1).fixedSize() }
    }

    private func choix(_ r: RayonVu, _ nom: String) -> some View {
        Button { choisir(r) } label: { if r.id == pays?.id { Label(nom, systemImage: "checkmark") } else { Text(nom) } }
    }
}

// MARK: - Le réglage

/// Choisir comment se rangent Direct, Films et Séries, en voyant ce que cela donne.
struct PagePresentation: View {
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation
    /// De vrais logos et de vraies affiches, pour les aperçus.
    @State private var images: [Genre: [String]] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                ForEach(Genre.allCases, id: \.self) { genre($0) }
                Text("Tu peux aussi la changer dans chaque onglet, avec le bouton aux trois traits.").font(.velvo(15)).foregroundStyle(Teinte.secondaire)
            }
            .padding(.horizontal, marge).padding(.vertical, 14)
        }
        .background(Teinte.fond)
        .navigationTitle("Présentation").navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: modele.prefs.presentations)
        .task(id: modele.edition) {
            let e = modele.etalage
            images = [
                .direct: Array((modele.maisons[.direct].map { e.chaines($0) } ?? []).lazy.compactMap(\.logo).prefix(24)),
                .films: modele.vitrine.films.compactMap(\.affiche), .series: modele.vitrine.series.compactMap(\.affiche),
            ]
        }
    }

    private func genre(_ g: Genre) -> some View {
        let choisie = modele.prefs.presentation(g)
        return VStack(alignment: .leading, spacing: 10) {
            Text(g.nom).font(.velvo(20, .gras)).accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 10) { ForEach(Presentation.allCases, id: \.self) { p in choix(p, g, p == choisie) } }
            // Deux lignes réservées : rien ne bouge quand on change.
            Text(choisie.detail(g)).font(.velvo(15)).foregroundStyle(Teinte.secondaire).lineLimit(2, reservesSpace: true)
        }
    }

    private func choix(_ p: Presentation, _ g: Genre, _ choisie: Bool) -> some View {
        Button { navigation.presenter(g, en: p, modele.prefs) } label: {
            VStack(spacing: 8) {
                Apercu(p: p, genre: g, images: images[g] ?? [])
                    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(choisie ? 1 : 0.14), lineWidth: choisie ? 2.5 : 1) }
                HStack(spacing: 5) {
                    if choisie { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                    Text(p.nom).font(.velvo(15, choisie ? .demi : .moyen))
                }
                .foregroundStyle(choisie ? .white : Teinte.secondaire).frame(minHeight: 22)
            }
            .contentShape(.rect)
        }
        .buttonStyle(Appui()).accessibilityElement(children: .ignore).accessibilityLabel("\(g.nom), \(p.nom)").accessibilityAddTraits(choisie ? [.isButton, .isSelected] : .isButton)
    }
}

/// L’écran en miniature.
private struct Apercu: View {
    let p: Presentation, genre: Genre, images: [String]

    var body: some View {
        Color.clear.frame(maxWidth: .infinity).frame(height: 148)
            .overlay(alignment: .topLeading) { dessin.padding(9) }
            .background(Teinte.bloc).clipShape(.rect(cornerRadius: 16, style: .continuous)).accessibilityHidden(true)
    }

    @ViewBuilder private var dessin: some View {
        switch p {
        case .liste:
            VStack(alignment: .leading, spacing: genre == .direct ? 5 : 6) {
                ForEach(0..<7, id: \.self) { i in
                    HStack(spacing: 7) {
                        image(i, genre == .direct ? 26 : 18)
                        textes(i, 62)
                    }
                }
            }
        case .colonnes:
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(0..<9, id: \.self) { i in
                        Capsule().fill(.white.opacity(i == 1 ? 0.9 : 0.28)).frame(width: CGFloat([22, 18, 24, 16, 21, 24, 17, 23, 19][i]), height: 4)
                            .padding(.horizontal, 4).frame(width: 32, height: 12, alignment: .leading)
                            .background(.white.opacity(i == 1 ? 0.26 : 0), in: .rect(cornerRadius: 4))
                    }
                }
                if genre == .direct {
                    VStack(alignment: .leading, spacing: 6) { ForEach(0..<7, id: \.self) { i in HStack(spacing: 6) { image(i, 21); textes(i, 40) } } }
                } else { cases(3, 20, 4) }
            }
        case .mosaique: cases(4, 24, 4)
        }
    }

    private func cases(_ n: Int, _ cote: CGFloat, _ lignes: Int) -> some View {
        VStack(alignment: .leading, spacing: genre == .direct ? 7 : 4) {
            ForEach(0..<(genre == .direct ? lignes + 2 : lignes), id: \.self) { i in
                HStack(spacing: 4) {
                    ForEach(0..<n, id: \.self) { j in
                        VStack(spacing: 3) {
                            image(i * n + j, cote)
                            if genre == .direct { Capsule().fill(.white.opacity(0.35)).frame(width: cote * 0.7, height: 2.5) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func image(_ i: Int, _ largeur: CGFloat) -> some View {
        let u = images.isEmpty ? nil : images[i % images.count]
        if genre == .direct, let u { TuileLogo(adresse: u, nom: "", largeur: largeur, hauteur: (largeur * 0.62).rounded(), rayon: 4) } else if let u { Affiche(adresse: u, titre: "", largeur: largeur, rayon: 3, taille: .vignette) } else {
            RoundedRectangle(cornerRadius: 4).fill(Teinte.de("\(i)")).frame(width: largeur, height: largeur * (genre == .direct ? 0.62 : 1.5))
        }
    }

    private func textes(_ i: Int, _ largeur: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Capsule().fill(.white.opacity(0.62)).frame(width: largeur * CGFloat([0.8, 1, 0.66, 0.9, 0.74, 1, 0.7][i % 7]), height: 3.5)
            Capsule().fill(.white.opacity(0.24)).frame(width: largeur * CGFloat([0.6, 0.72, 0.9, 0.5, 0.82, 0.64, 0.56][i % 7]), height: 3)
        }
    }
}
