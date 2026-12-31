import SwiftUI
import VelvoCoeur

@main struct VelvoApp: App {
    @UIApplicationDelegateAdaptor private var delegue: DelegueAppli
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Depart(delegue: delegue).preferredColorScheme(.dark).tint(.white).font(.velvo(17))
        }
        .onChange(of: phase, initial: true) { avant, ici in
            if ici == .active { delegue.ouvrir().rafraichir() } else if avant != ici, let m = delegue.modele {
                m.lecture.seance.noter()
                m.prefs.ecrire()
            }
        }
    }
}

private struct Depart: View {
    let delegue: DelegueAppli
    var body: some View {
        if let m = delegue.modele { Racine().environment(m) } else { Teinte.fond.ignoresSafeArea() }
    }
}

@Observable final class DelegueAppli: NSObject, UIApplicationDelegate {
    /// Absent tant que rien de ce que l’appli a gardé ne se laisse lire : iOS la prépare parfois avant le premier déverrouillage de l’iPhone. Elle se croirait neuve, et effacerait tout en l’enregistrant.
    private(set) var modele: Modele?
    /// Seul le lecteur se couche ; tout le reste se regarde debout.
    private static var paysage = false

    @discardableResult func ouvrir() -> Modele {
        if let modele { return modele }
        let m = Modele()
        modele = m
        return m
    }
    func applicationProtectedDataDidBecomeAvailable(_: UIApplication) { ouvrir() }

    func application(_: UIApplication, didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        if Fichiers.lisibles { ouvrir() }
        // Le lecteur suit l’iPhone quand on le tourne.
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        if let f = UIFont(name: "InstrumentSans-SemiBold", size: 11) { for e in [UIControl.State.normal, .selected] { UITabBarItem.appearance().setTitleTextAttributes([.font: f], for: e) } }
        return true
    }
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
            // Un refus arrive d’un autre fil que le principal : sans `@Sendable`, Swift arrêterait l’appli.
            s.requestGeometryUpdate(.iOS(interfaceOrientations: oui ? .landscape : .portrait)) { @Sendable _ in }
        }
    }

    /// L’écran est debout, et n’a pas à bouger.
    static var debout: Bool { !paysage && UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.allSatisfy { $0.effectiveGeometry.interfaceOrientation.isPortrait } }

    /// Remet l’écran debout, et attend la fin du mouvement.
    static func redresser() async {
        if debout { return }
        tourner(paysage: false)
        for _ in 0..<40 where !debout { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .milliseconds(400))
    }
}

/// L’appli, et le rideau devant tant qu’il n’y a aucune source.
struct Racine: View {
    @Environment(Modele.self) private var modele
    @State private var rideau: Bool?

    var body: some View {
        let devant = rideau ?? modele.sources.isEmpty
        ZStack {
            Teinte.fond.ignoresSafeArea()
            if !modele.sources.isEmpty { Onglets().accessibilityHidden(devant) }
            if devant { Connexion { rideau = false }.zIndex(1) }
        }
        .onAppear { rideau = modele.sources.isEmpty }
        .onChange(of: modele.sources.isEmpty) {
            guard modele.sources.isEmpty else { return }
            // Une vidéo rangée en bas ne continue pas derrière le rideau.
            modele.lecture.arreter()
            rideau = true
        }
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
    /// Le choix des groupes que l’on garde.
    case groupes(Genre)
    case ceSoir, favoris, maListe, telechargements, reglages, masquees, presentation
}
enum Onglet: Hashable {
    case accueil, direct, films, series, recherche
    init(_ g: Genre) { self = switch g { case .direct: .direct; case .films: .films; case .series: .series } }
}

/// Où l’on se trouve dans l’appli.
@Observable final class Navigation {
    var onglet = Onglet.accueil
    var chemins: [Onglet: [Lieu]] = [:]
    /// La catégorie que l’on regarde, quand elles se rangent en colonnes.
    var choisies: [Genre: String] = [:]
    func aller(_ l: Lieu) { chemins[onglet, default: []].append(l) }
    func ouvrir(_ o: Onglet) { onglet = o }
    /// Ferme ces pages, et celles que l’on avait ouvertes depuis.
    func quitter(_ perdue: (Lieu) -> Bool) {
        for (o, l) in chemins { if let i = l.firstIndex(where: perdue) { chemins[o] = Array(l[..<i]) } }
    }
    /// Une catégorie s’ouvre dans l’onglet de son genre : le retour y mène à l’Annuaire. En colonnes, elle est déjà sur la première page.
    func ouvrir(_ k: Categorie, en p: Presentation) {
        onglet = Onglet(k.genre)
        choisies[k.genre] = k.id
        chemins[onglet] = p == .colonnes ? [] : [.categorie(k.genre, k.id)]
    }
    /// Change la présentation d’un genre, en restant sur la catégorie que l’on regarde.
    func presenter(_ g: Genre, en p: Presentation, _ prefs: Preferences, depuis categorie: String? = nil) {
        if let categorie { choisies[g] = categorie }
        prefs.presentations[g] = p
        // En colonnes, tout se passe sur la première page.
        if p == .colonnes { chemins[Onglet(g)] = [] }
    }
}

struct Onglets: View {
    @Environment(Modele.self) private var modele
    @State private var navigation = Navigation()

    var body: some View {
        @Bindable var lecture = modele.lecture
        @Bindable var rappels = modele.rappels
        ZStack {
            onglets
                // Ces pages se regardent debout : pendant que le lecteur est couché, elles ne changent pas de mise en page.
                .environment(\.horizontalSizeClass, .compact).environment(\.verticalSizeClass, .regular)
                .environment(\.recouvert, lecture.pleinEcran).environment(\.placeEnBas, lecture.reduit ? Lecteur.Barre.place : 0)
                .opacity(lecture.couvre ? 0 : 1).animation(nil, value: lecture.couvre)
                .accessibilityHidden(lecture.pleinEcran)
            // Au-dessus des pages, et non dans un écran à part : debout, on le tire vers le bas pour les retrouver.
            if lecture.pleinEcran || lecture.reduit {
                Lecteur()
                    .transition(lecture.couche || lecture.reduit || lecture.arrivee == .surPlace ? AnyTransition.opacity : AnyTransition.offset(y: 1100)).zIndex(1)
            }
        }
        .environment(navigation)
        // Une page ouverte sur une catégorie que l’on vient de masquer n’a plus rien à montrer.
        .onChange(of: modele.edition) {
            navigation.quitter { l in
                switch l {
                case let .categorie(_, id), let .tout(_, id): modele.etalage.categorie(id) == nil
                default: false
                }
            }
        }
        .sheet(isPresented: $lecture.telecommande) { Telecommande().environment(modele).font(.velvo(17)) }
        .alert("Les notifications sont coupées", isPresented: $rappels.refuse) {
            Button("Ouvrir les réglages") { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) } }
            Button("Plus tard", role: .cancel) {}
        } message: { Text("Autorise-les pour être prévenu avant le début d’un programme.") }
    }

    private var onglets: some View {
        TabView(selection: $navigation.onglet) {
            Tab(value: Onglet.accueil) { pile(.accueil) { Accueil().modifier(PlaceEnBas()) } } label: { repere("Accueil", "house") }
            Tab(value: Onglet.direct) { pile(.direct) { Rayonnages(genre: .direct) } } label: { repere("Direct", "tv") }
            Tab(value: Onglet.films) { pile(.films) { Rayonnages(genre: .films) } } label: { repere("Films", "film") }
            Tab(value: Onglet.series) { pile(.series) { Rayonnages(genre: .series) } } label: { repere("Séries", "rectangle.stack") }
            Tab(value: Onglet.recherche, role: .search) { pile(.recherche) { Recherche().modifier(PlaceEnBas()) } }
        }
        .tabBarMinimizeBehavior(.never)
        // La recherche s’ouvre avec son clavier, et la fermer ramène à l’onglet d’où l’on venait.
        .tabViewSearchActivation(.searchTabSelection)
        .modifier(BarreTele())
    }

    /// Une icône fine : iOS remplit d’office celles de la barre.
    private func repere(_ nom: String, _ icone: String) -> some View { Label { Text(nom) } icon: { Image(systemName: icone).environment(\.symbolVariants, .none) } }

    private func pile<V: View>(_ o: Onglet, @ViewBuilder _ racine: () -> V) -> some View {
        NavigationStack(path: Binding { navigation.chemins[o] ?? [] } set: { navigation.chemins[o] = $0 }) {
            racine().navigationDestination(for: Lieu.self) { l in
                if case let .categorie(g, id) = l { EnContinu(genre: g, depart: id) } else { page(l).modifier(PlaceEnBas()) }
            }
        }
    }

    @ViewBuilder private func page(_ l: Lieu) -> some View {
        switch l {
        case let .categorie(g, id): EnContinu(genre: g, depart: id)
        case let .tout(g, id): PageTout(genre: g, id: id)
        case let .oeuvre(g, id): PageOeuvre(genre: g, id: id)
        case let .chaine(id): PageChaine(id: id)
        case let .groupes(g): ChoixGroupes(genre: g)
        case .ceSoir: CeSoir()
        case .favoris: MesChaines()
        case .maListe: MaListe()
        case .telechargements: PageTelechargements()
        case .reglages: Reglages()
        case .masquees: CategoriesMasquees()
        case .presentation: PagePresentation()
        }
    }
}
