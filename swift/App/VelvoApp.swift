import SwiftUI
import VelvoCoeur

@main struct VelvoApp: App {
    @UIApplicationDelegateAdaptor private var delegue: DelegueAppli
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

final class DelegueAppli: NSObject, UIApplicationDelegate {
    /// Le lecteur se regarde couché, tout le reste debout.
    static var paysage = false

    func application(_: UIApplication, supportedInterfaceOrientationsFor _: UIWindow?) -> UIInterfaceOrientationMask { Self.paysage ? .landscape : .portrait }
    func application(_: UIApplication, handleEventsForBackgroundURLSession _: String, completionHandler fini: @escaping () -> Void) { MagasinFichiers.reveil = fini }

    static func tourner(paysage oui: Bool) {
        paysage = oui
        for s in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for f in s.windows {
                var c = f.rootViewController
                while let v = c {
                    v.setNeedsUpdateOfSupportedInterfaceOrientations()
                    c = v.presentedViewController
                }
            }
            s.requestGeometryUpdate(.iOS(interfaceOrientations: oui ? .landscape : .portrait)) { _ in }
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

enum Lieu: Hashable {
    /// La liste en continu, à partir de cette catégorie.
    case categorie(Genre, String)
    /// Tous les titres d’une catégorie, en grille.
    case tout(Genre, String)
    case oeuvre(Genre, String)
    /// Le programme d’une chaîne.
    case chaine(String)
    case ceSoir, favoris, maListe, telechargements, reglages, masquees
}
enum Onglet: Hashable { case accueil, direct, films, series, recherche }

/// Où l’on se trouve dans l’appli.
@Observable final class Navigation {
    var onglet = Onglet.accueil
    var chemins: [Onglet: [Lieu]] = [:]
    func aller(_ l: Lieu) { chemins[onglet, default: []].append(l) }
    func ouvrir(_ o: Onglet) { onglet = o }
    /// Une catégorie s’ouvre dans l’onglet de son genre : le retour y mène à l’Annuaire.
    func ouvrir(_ k: Categorie) {
        onglet = switch k.genre { case .direct: .direct; case .films: .films; case .series: .series }
        chemins[onglet] = [.categorie(k.genre, k.id)]
    }
}

struct Onglets: View {
    @Environment(Modele.self) private var modele
    @State private var navigation = Navigation()

    var body: some View {
        @Bindable var lecture = modele.lecture
        @Bindable var rappels = modele.rappels
        TabView(selection: $navigation.onglet) {
            Tab("Accueil", systemImage: "house.fill", value: Onglet.accueil) { pile(.accueil) { Accueil() } }
            Tab("Direct", systemImage: "tv", value: Onglet.direct) { pile(.direct) { Annuaire(genre: .direct) } }
            Tab("Films", systemImage: "film", value: Onglet.films) { pile(.films) { Annuaire(genre: .films) } }
            Tab("Séries", systemImage: "rectangle.stack", value: Onglet.series) { pile(.series) { Annuaire(genre: .series) } }
            Tab(value: Onglet.recherche, role: .search) { pile(.recherche) { Recherche() } }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .modifier(BarreTele())
        .environment(navigation)
        .fullScreenCover(isPresented: $lecture.pleinEcran) { Lecteur().environment(modele).font(.velvo(17)) }
        .sheet(isPresented: $lecture.telecommande) { Telecommande().environment(modele).font(.velvo(17)) }
        .alert("Les notifications sont coupées", isPresented: $rappels.refuse) {
            Button("Ouvrir les réglages") { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) } }
            Button("Plus tard", role: .cancel) {}
        } message: { Text("Autorise-les pour être prévenu avant le début d’un programme.") }
    }

    private func pile<V: View>(_ o: Onglet, @ViewBuilder _ racine: () -> V) -> some View {
        NavigationStack(path: Binding { navigation.chemins[o] ?? [] } set: { navigation.chemins[o] = $0 }) {
            racine().navigationDestination(for: Lieu.self) { l in
                switch l {
                case let .categorie(g, id): EnContinu(genre: g, depart: id)
                case let .tout(g, id): PageTout(genre: g, id: id)
                case let .oeuvre(g, id): PageOeuvre(genre: g, id: id)
                case let .chaine(id): PageChaine(id: id)
                case .ceSoir: CeSoir()
                case .favoris: MesChaines()
                case .maListe: MaListe()
                case .telechargements: PageTelechargements()
                case .reglages: Reglages()
                case .masquees: CategoriesMasquees()
                }
            }
        }
    }
}
