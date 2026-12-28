import SwiftUI
import VelvoCoeur

@main struct VelvoApp: App {
    @State private var modele = Modele()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Racine().environment(modele).preferredColorScheme(.dark).tint(.white).font(.velvo(17))
        }
        .onChange(of: phase) {
            if phase == .active { modele.rafraichir() } else {
                modele.lecture.seance.noter()
                modele.prefs.ecrire()
            }
        }
    }
}

/// L’appli, et le rideau devant tant qu’il n’y a aucune source.
struct Racine: View {
    @Environment(Modele.self) private var modele
    @State private var rideau: Bool?

    var body: some View {
        ZStack {
            Teinte.fond.ignoresSafeArea()
            if !modele.sources.isEmpty { Onglets() }
            if rideau ?? modele.sources.isEmpty { Connexion { rideau = false }.zIndex(1) }
        }
        .onAppear { rideau = modele.sources.isEmpty }
        .onChange(of: modele.sources.isEmpty) { if modele.sources.isEmpty { rideau = true } }
    }
}

enum Lieu: Hashable { case oeuvre(Genre, String), categorie(Genre, String), ceSoir, tout(Genre, String) }
enum Onglet: Hashable { case accueil, direct, films, series, recherche }

/// Où l’on se trouve dans l’appli.
@Observable final class Navigation {
    var onglet = Onglet.accueil
    var chemins: [Onglet: [Lieu]] = [:]
    func aller(_ l: Lieu) { chemins[onglet, default: []].append(l) }
    func ouvrir(_ o: Onglet) { onglet = o }
}

struct Onglets: View {
    @Environment(Modele.self) private var modele
    @State private var navigation = Navigation()

    var body: some View {
        @Bindable var lecture = modele.lecture
        TabView(selection: $navigation.onglet) {
            Tab("Accueil", systemImage: "house.fill", value: Onglet.accueil) { pile(.accueil) { Accueil() } }
            Tab("Direct", systemImage: "tv", value: Onglet.direct) { pile(.direct) { Direct() } }
            Tab("Films", systemImage: "film", value: Onglet.films) { pile(.films) { Rayon(genre: .films) } }
            Tab("Séries", systemImage: "rectangle.stack", value: Onglet.series) { pile(.series) { Rayon(genre: .series) } }
            Tab(value: Onglet.recherche, role: .search) { pile(.recherche) { Recherche() } }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .environment(navigation)
        .fullScreenCover(isPresented: $lecture.pleinEcran) { Lecteur().environment(modele) }
    }

    private func pile<V: View>(_ o: Onglet, @ViewBuilder _ racine: () -> V) -> some View {
        NavigationStack(path: Binding { navigation.chemins[o] ?? [] } set: { navigation.chemins[o] = $0 }) {
            racine().navigationDestination(for: Lieu.self) { l in
                switch l {
                case let .oeuvre(g, id): Fiche(genre: g, id: id)
                case let .categorie(g, id): PageCategorie(genre: g, id: id)
                case let .tout(g, titre): PageTout(genre: g, titre: titre)
                case .ceSoir: CeSoir()
                }
            }
        }
    }
}
