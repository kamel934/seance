import SwiftUI
import VelvoCoeur

/// Le lecteur : couché, il prend tout l’écran ; debout, l’image est en haut et la suite dessous. Tirée vers le bas, elle se range au-dessus des onglets.
struct Lecteur: View {
    /// La vidéo rangée en bas, alignée sur la barre des onglets.
    enum Barre {
        static let bord: CGFloat = 21, hauteur: CGFloat = 62, image: CGFloat = 110, rayon: CGFloat = 16
        /// Les onglets et un peu d’air, au-dessus de la marge du bas.
        static let dessous: CGFloat = 57
        /// Ce qu’elle cache des pages.
        static let place: CGFloat = 78
    }

    @Environment(Modele.self) private var modele
    @State private var visibles = true
    @State private var attente: Task<Void, Never>?
    @State private var remplir = false
    /// Couché, la liste des chaînes couvre un bord de l’image. Debout, elle est dessous et ne gêne rien.
    @State private var chaines = false
    @State private var televiseurs = false
    @State private var glisse: Double?
    @State private var saut: Saut?
    @State private var sansSuite = false
    /// L’écran a déjà pris le sens voulu.
    @State private var pose = false
    /// Où le doigt tient l’image : 0 en haut, 1 rangée en bas. Absent quand il ne la tient pas.
    @State private var chemin: CGFloat?
    /// De combien la barre descend sous le doigt, pour s’en aller.
    @State private var chute: CGFloat = 0
    @GestureState private var doigt = false
    /// Le son et la luminosité, et le doigt posé sur l’image qui va peut-être les régler.
    @State private var niveaux = SonEtLumiere()
    @GestureState private var appuye = false
    /// Le doigt vient de se lever : ses derniers touchers ne comptent pas encore.
    @State private var relache: Task<Void, Never>?

    private struct Saut: Equatable { var secondes: Double, n: Int }

    var body: some View {
        let l = modele.lecture, s = l.seance, enVa = l.sEnVa, couche = l.couche
        GeometryReader { g in
            let droit = g.size.height >= g.size.width
            // À l’ouverture, l’écran est encore debout : on ne montre pas une mise en page qu’il va quitter aussitôt.
            let debout = droit && !enVa && (pose || !couche)
            scene(g.size, debout).onChange(of: droit, initial: true) { if droit != l.couche { pose = true } }
        }
        // Le clavier d’une page passe devant la vidéo rangée en bas, sans la pousser.
        .ignoresSafeArea(.keyboard)
        .statusBarHidden(l.couche).persistentSystemOverlays(visibles || !l.couche ? .automatic : .hidden)
        .onAppear {
            DelegueAppli.tourner(paysage: l.couche)
            UIApplication.shared.isIdleTimerDisabled = true
            retarder()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in l.pivoter() }
        .onChange(of: l.couche) {
            chaines = false
            montrer()
        }
        .onChange(of: l.pleinEcran) {
            if !l.pleinEcran { return }
            // Rangée en bas puis rouverte couchée : là non plus, on ne montre pas l’écran debout qu’elle quitte.
            if l.couche { pose = false }
            (chemin, chute) = (nil, 0)
            montrer()
        }
        // iOS a repris le geste à son compte : l’image revient où elle était.
        .onChange(of: doigt) { if !doigt { reprendre() } }
        // Le toucher simple n’arrive qu’un instant après le doigt, le temps d’en attendre un second : ce n’en était pas un.
        .onChange(of: appuye) { if !appuye, niveaux.lever() { lacher(apres: 450) } }
        .sensoryFeedback(.impact(weight: .light), trigger: l.reduit)
        .sensoryFeedback(.impact(weight: .medium), trigger: niveaux.genre) { $1 != nil }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            attente?.cancel()
            // Refermé sous le doigt : plus rien ne dirait qu’il s’est levé.
            if niveaux.lever() { modele.lecture.tiree = false }
        }
        .onChange(of: s.media?.cle) { (sansSuite, glisse) = (false, nil); montrer() }
        .onChange(of: s.joue) { UIApplication.shared.isIdleTimerDisabled = s.joue; montrer() }
        .onChange(of: s.phase) { retarder() }
        .onChange(of: chaines) { retarder() }
        .onChange(of: glisse) { retarder() }
        .onChange(of: l.menu) { retarder() }
        .onChange(of: niveaux.genre) { retarder() }
        .onChange(of: hauteurCommandes, initial: true) { l.vlc.monterSousTitres(de: hauteurCommandes) }
        .sheet(isPresented: $televiseurs) { ChoixTele(media: s.media) }
        .preferredColorScheme(.dark)
    }

    /// Du haut de l’écran à la barre du bas, c’est toujours la même image : jamais recréée, la vidéo ne s’interrompt pas.
    private func scene(_ taille: CGSize, _ debout: Bool) -> some View {
        let petit = modele.lecture.enBas
        let p: CGFloat = debout ? chemin ?? (petit ? 1 : 0) : 0
        // Elle descend avec le doigt, et ne rapetisse vraiment qu’en arrivant.
        let fin: CGFloat = p * p, echelle: CGFloat = 1 - (1 - Barre.image / max(1, taille.width)) * fin
        let haut: CGFloat = (taille.width * 9 / 16).rounded(), course: CGFloat = max(1, taille.height - Barre.dessous - Barre.hauteur)
        // Ce qui est écrit sous l’image disparaît d’abord, puis la page revient : leurs mots ne se mêlent pas. À l’arrivée, la barre se montre et l’image en prend les coins.
        let arrivee: CGFloat = max(0, p * 4 - 3), noir = Double(1 - fin), suite = Double(max(0, 1 - p * 3))
        return ZStack(alignment: .topLeading) {
            // Plus grand que l’écran : pendant qu’il monte ou descend, iOS ne sait plus quelles marges lui faire couvrir.
            Color.black.padding(-200).opacity(noir).allowsHitTesting(!petit)
            // D’un seul bloc : même lancées d’un coup sec, l’image, sa suite et sa barre ne se séparent pas.
            ZStack(alignment: .topLeading) {
                if debout, p < 1 { SousImage().padding(.top, haut).opacity(suite).allowsHitTesting(p == 0).transition(Self.suiteApres) }
                if debout, p > 0 { barre(taille.width, course, petit, vue: Double(max(0.02, arrivee))) }
                ecran(debout, p, arrondi: Barre.rayon / echelle * arrivee)
                    .frame(width: debout ? taille.width : nil, height: debout ? haut : nil)
                    .scaleEffect(echelle, anchor: .topLeading).offset(x: Barre.bord * fin)
                    .allowsHitTesting(!petit).simultaneousGesture(tirer(course), isEnabled: debout && !petit)
            }
            .offset(y: course * p + chute)
        }
    }

    /// Sous le doigt, elle se montre à mesure que l’image arrive. Lâchée, elle attend que l’image soit presque en place ; et elle s’efface dès que l’image repart.
    private func barre(_ largeur: CGFloat, _ course: CGFloat, _ petit: Bool, vue: Double) -> some View {
        BarreReduite(enchaine: !sansSuite)
            .frame(width: max(0, largeur - 2 * Barre.bord), height: Barre.hauteur)
            .allowsHitTesting(petit).simultaneousGesture(lever(course))
            .animation(chemin == nil ? Self.enDernier : nil) { $0.opacity(vue) }
            .offset(x: Barre.bord)
            .transition(Self.barreApres)
    }
    private static let enDernier = Animation.easeOut(duration: 0.16).delay(0.18)
    private static let barreApres = AnyTransition.asymmetric(insertion: AnyTransition.opacity.animation(enDernier), removal: AnyTransition.opacity.animation(.easeOut(duration: 0.1)))
    /// Quand l’image remonte, la suite attend que le noir ait couvert la page.
    private static let suiteApres = AnyTransition.asymmetric(insertion: AnyTransition.opacity.animation(.easeOut(duration: 0.22).delay(0.14)), removal: AnyTransition.opacity.animation(.easeOut(duration: 0.1)))

    /// L’image, et tout ce qui se pose dessus. `p` : de 0, en haut, à 1, rangée en bas.
    private func ecran(_ debout: Bool, _ p: CGFloat, arrondi: CGFloat) -> some View {
        let l = modele.lecture, s = l.seance, petit = l.enBas, bords: Edge.Set = debout ? [] : .all
        let volet = chaines && !debout, vues = niveaux.genre == nil ? Double(max(0, 1 - p * 5)) : 0
        return ZStack {
            Group { if s.essai?.moteur == .vlc { VueVLC(pilote: l.vlc, remplir: remplir && !debout, arrondi: arrondi) } else { VueApple(pilote: l.apple, remplir: remplir && !debout, arrondi: arrondi, accrochee: l.arrivee != .monte) } }.ignoresSafeArea(edges: bords)
            if s.surTele { surAirPlay.ignoresSafeArea(edges: bords) }
            if !petit {
                gestes.ignoresSafeArea(edges: bords)
                if let saut { voileSaut(saut, debout ? 180 : 320).ignoresSafeArea(edges: bords) }
                if s.phase == .chargement, glisse == nil, !visibles || volet { ProgressView().controlSize(.large).tint(.white).allowsHitTesting(false) }
                if s.phase == .panne, let p = s.panne { PanneLecture(p: p, debout: debout) }
            }
            // Rangée en bas, le compte à rebours continue sans se montrer.
            if s.phase == .fin, let r = s.media?.suivant, !sansSuite { Suivant(r: r, debout: debout) { l.passerAuSuivant() } arreter: { withAnimation { sansSuite = true } }.opacity(petit ? 0 : 1).accessibilityHidden(petit) }
            if !petit, !volet, visibles || s.phase == .panne { Commandes(debout: debout, chaines: $chaines, televiseurs: $televiseurs, glisse: $glisse, remplir: $remplir, toucher: retarder).opacity(vues).transition(.opacity) }
            if volet { voletChaines }
            if let g = niveaux.genre { Jauge(niveaux: niveaux, genre: g).frame(maxHeight: .infinity, alignment: .top).padding(.top, debout ? 14 : 20).allowsHitTesting(false).transition(.opacity) }
            if l.sEnVa { Color.black.ignoresSafeArea() }
        }
    }

    // MARK: Ranger, rouvrir

    /// Debout, l’image suit le doigt vers le bas. Lâchée assez loin, ou d’un coup sec, elle se range.
    private func tirer(_ course: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .updating($doigt) { _, d, _ in d = true }
            .onChanged { v in
                let l = modele.lecture, y = v.translation.height
                if chemin == nil {
                    guard l.pleinEcran, !l.couche, !l.sEnVa, !l.tiree, glisse == nil, y > abs(v.translation.width) else { return }
                    l.tiree = true
                    l.couvrir(false)
                }
                chemin = min(1, max(0, (y - 14) / course))
            }
            .onEnded { v in
                guard chemin != nil else { return }
                let l = modele.lecture, y = v.translation.height, vite = v.velocity.height
                if vite > 500 || (vite > -200 && y > course * 0.2) { l.reduire() } else { l.couvrir(true) }
                withAnimation(Lecture.mouvement) { chemin = nil }
                lacher()
            }
    }

    /// Sur la barre : vers le haut, la vidéo remonte avec le doigt ; vers le bas, elle s’arrête.
    private func lever(_ course: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .updating($doigt) { _, d, _ in d = true }
            .onChanged { v in
                let l = modele.lecture, y = v.translation.height
                if chemin == nil {
                    guard l.reduit, !l.tiree, abs(y) > abs(v.translation.width) else { return }
                    l.tiree = true
                }
                (chemin, chute) = (min(1, max(0, 1 + (y + 10) / course)), max(0, y - 10))
            }
            .onEnded { v in
                guard chemin != nil else { return }
                let l = modele.lecture, y = v.translation.height, vite = v.velocity.height
                lacher()
                if y > 45 || (y > 0 && vite > 500) {
                    withAnimation(.easeOut(duration: 0.22)) { chute = 140 }
                    return l.retirer()
                }
                if y < 0, vite < -500 || (vite < 200 && -y > course * 0.2) { l.agrandir() }
                withAnimation(Lecture.mouvement) { (chemin, chute) = (nil, 0) }
            }
    }

    /// Le bouton sous le doigt reçoit son toucher au même instant : il l’ignore encore un peu.
    private func lacher(apres attente: Int = 150) {
        relache?.cancel()
        relache = Task {
            try? await Task.sleep(for: .milliseconds(attente))
            if Task.isCancelled { return }
            (modele.lecture.tiree, relache) = (false, nil)
        }
    }

    /// Le geste s’est arrêté sans que le doigt se lève. S’il s’est levé, tout est déjà remis en place.
    private func reprendre() {
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            let l = modele.lecture
            guard !doigt, chemin != nil, l.pleinEcran || l.reduit else { return }
            if l.pleinEcran { l.couvrir(true) }
            withAnimation(Lecture.mouvement) { (chemin, chute) = (nil, 0) }
            lacher()
        }
    }

    // MARK: Commandes visibles

    private static let patience: Double = {
        #if DEBUG
        // Le robot des essais est lent : les commandes l’attendent.
        if let s = ProcessInfo.processInfo.environment["VELVO_PATIENCE"].flatMap(Double.init) { return s }
        #endif
        return 4
    }()

    private var voletOuvert: Bool { chaines && modele.lecture.couche }

    /// Ce que les commandes prennent en bas de l’image : les sous-titres passent au-dessus.
    private var hauteurCommandes: CGFloat {
        if !visibles || voletOuvert || modele.lecture.reduit { return 0 }
        return !modele.lecture.couche ? 44 : modele.lecture.seance.enDirect ? 138 : 98
    }

    private func montrer() {
        withAnimation(.easeOut(duration: 0.2)) { visibles = true }
        retarder()
    }
    /// Les commandes s’effacent d’elles-mêmes, sauf si l’on s’en sert.
    private func retarder() {
        attente?.cancel()
        attente = Task {
            try? await Task.sleep(for: .seconds(Self.patience))
            let l = modele.lecture, s = l.seance
            if Task.isCancelled || voletOuvert || glisse != nil || televiseurs || l.menu != nil || niveaux.genre != nil || !s.joue || s.phase != .lecture || UIAccessibility.isVoiceOverRunning { return }
            withAnimation(.easeIn(duration: 0.35)) { visibles = false }
        }
    }

    // MARK: Gestes

    private var gestes: some View {
        let l = modele.lecture, direct = l.seance.enDirect
        return GeometryReader { g in
            Color.clear.contentShape(.rect)
                .gesture(SpatialTapGesture(count: 2).exclusively(before: SpatialTapGesture()).onEnded { v in
                    if l.tiree { return }
                    switch v {
                    case let .first(t): if direct { basculer() } else { sauter(t.location.x, g.size.width) }
                    // Pendant un saut, chaque nouvelle touche ajoute dix secondes.
                    case let .second(t): if saut != nil { sauter(t.location.x, g.size.width) } else { basculer() }
                    }
                })
                .simultaneousGesture(MagnifyGesture().onEnded { v in if l.couche, !l.tiree { withAnimation(.smooth(duration: 0.3)) { remplir = v.magnification > 1 } } })
                .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
                    let y = v.translation.height
                    // Debout, tirer l’image la range.
                    guard l.couche, !l.tiree, abs(y) > 60, abs(y) > abs(v.translation.width) * 1.5 else { return }
                    if direct { l.zapper(y < 0 ? 1 : -1) } else if y > 90 { l.fermer() }
                })
                .simultaneousGesture(regler(g.size))
        }
        .accessibilityElement().accessibilityLabel("Vidéo").accessibilityHint("Affiche ou masque les commandes").accessibilityAddTraits(.isButton).accessibilityAction { basculer() }.accessibilityIdentifier("video")
        .sensoryFeedback(.impact(weight: .light), trigger: saut?.n)
        .sensoryFeedback(.selection, trigger: l.seance.enDirect ? l.seance.media?.cle : nil)
    }

    /// Rester appuyé, puis monter ou descendre : à droite le son, à gauche la luminosité.
    private func regler(_ taille: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($appuye) { _, a, _ in a = true }
            .onChanged { v in
                // Debout, l’image est tout en haut : le doigt a moins de place pour monter.
                niveaux.suivre(v.translation, v.startLocation.x < taille.width / 2 ? .lumiere : .son, course: max(170, taille.height * 0.6)) {
                    let l = modele.lecture
                    // Levé puis aussitôt reposé, pour monter encore : c’est le même geste qui continue.
                    guard l.pleinEcran, !l.sEnVa, !l.tiree || relache != nil, glisse == nil, !voletOuvert else { return false }
                    relache?.cancel()
                    (l.tiree, relache) = (true, nil)
                    return true
                }
            }
            .onEnded { v in niveaux.finir(v.translation) }
    }

    private func basculer() {
        if modele.lecture.tiree { return }
        if voletOuvert { return withAnimation(.snappy) { chaines = false } }
        if visibles { withAnimation(.easeIn(duration: 0.2)) { visibles = false } } else { montrer() }
    }

    private func sauter(_ x: CGFloat, _ largeur: CGFloat) {
        let sens: Double = x < largeur * 0.4 ? -1 : x > largeur * 0.6 ? 1 : 0
        if sens == 0 { return basculer() }
        modele.lecture.seance.sauter(sens * 10)
        let cumule = saut.map { $0.secondes.sign == sens.sign ? $0.secondes : 0 } ?? 0
        let n = (saut?.n ?? 0) + 1
        withAnimation(.easeOut(duration: 0.12)) { saut = Saut(secondes: cumule + sens * 10, n: n) }
        Task {
            try? await Task.sleep(for: .milliseconds(750))
            if saut?.n == n { withAnimation(.easeIn(duration: 0.2)) { saut = nil } }
        }
    }

    private func voileSaut(_ s: Saut, _ largeur: CGFloat) -> some View {
        let avant = s.secondes > 0
        return HStack {
            if avant { Spacer() }
            VStack(spacing: 8) {
                Image(systemName: avant ? "forward.fill" : "backward.fill").font(.system(size: 30))
                Text("\(Int(abs(s.secondes))) secondes").font(.velvo(17, .demi)).monospacedDigit().contentTransition(.numericText())
            }
            .frame(width: largeur).frame(maxHeight: .infinity)
            .background { LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: avant ? .trailing : .leading, endPoint: avant ? .leading : .trailing) }
            if !avant { Spacer() }
        }
        .allowsHitTesting(false).transition(.opacity)
    }

    // MARK: Volet

    private var voletChaines: some View {
        HStack(spacing: 0) {
            VoletChaines { withAnimation(.snappy) { chaines = false } }
                .frame(width: 390).frame(maxHeight: .infinity)
                .background { Color.black.opacity(0.5).background(.ultraThinMaterial).ignoresSafeArea() }
            Spacer(minLength: 0)
        }
        .transition(.move(edge: .leading))
    }

    private var surAirPlay: some View {
        VStack(spacing: 12) {
            Image(systemName: "airplay.video").font(.system(size: 54, weight: .light))
            Text("La vidéo passe sur ta télé").font(.velvo(20, .demi))
        }
        .foregroundStyle(.white.opacity(0.9)).frame(maxWidth: .infinity, maxHeight: .infinity).background(.black)
    }
}

// MARK: - Commandes

private struct Commandes: View {
    /// L’image n’occupe que le haut de l’écran : tout y est plus petit, et ce qui passe est écrit dessous.
    let debout: Bool
    @Binding var chaines: Bool
    @Binding var televiseurs: Bool
    @Binding var glisse: Double?
    @Binding var remplir: Bool
    let toucher: () -> Void
    @Environment(Modele.self) private var modele

    var body: some View {
        let l = modele.lecture, s = l.seance
        ZStack {
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom).frame(height: debout ? 80 : 130)
                Spacer(minLength: 0)
                // Pas plus haut qu’il ne faut : les sous-titres d’un film passent juste au-dessus de sa frise.
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom).frame(height: debout ? 90 : s.enDirect ? 240 : 170)
            }
            .ignoresSafeArea(edges: debout ? [] : .all).allowsHitTesting(false)
            VStack(spacing: 0) {
                haut
                Spacer(minLength: 0)
                if !s.enDirect { basFilm } else if debout { basDebout } else { basDirect }
            }
            .padding(.top, debout ? 8 : 14).padding(.bottom, debout ? 2 : 6).padding(.horizontal, debout ? 10 : 0)
            if s.phase != .panne, s.phase != .fin || s.media?.suivant == nil { milieu }
        }
        .foregroundStyle(.white)
    }

    private var haut: some View {
        let l = modele.lecture, s = l.seance
        return HStack(spacing: 14) {
            bouton("xmark", "Fermer") { l.fermer() }
            if debout { bouton("chevron.down", "Ranger en bas") { l.reduire() } }
            if !debout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.media?.titre ?? "").font(.velvo(20, .demi)).lineLimit(1)
                    if let t = s.media?.sousTitre { Text(t).font(.velvo(15)).foregroundStyle(.white.opacity(0.8)).lineLimit(1) }
                }
            }
            Spacer(minLength: 20)
            GlassEffectContainer(spacing: debout ? 8 : 10) {
                HStack(spacing: debout ? 8 : 10) {
                    if s.phase == .lecture { bouton("pip.enter", "Petite fenêtre") { l.rapetisser() } }
                    if !debout {
                        bouton("rectangle.portrait.rotate", "Passer en portrait") { l.tourner() }
                        bouton(remplir ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", remplir ? "Image entière" : "Remplir l’écran") { withAnimation(.smooth(duration: 0.3)) { remplir.toggle() }; toucher() }
                    }
                    bouton("airplay.video", "Sur la télé") { televiseurs = true }
                }
            }
        }
    }
    private func bouton(_ icone: String, _ nom: String, _ faire: @escaping () -> Void) -> some View { BoutonRond(icone: icone, nom: nom, taille: debout ? 44 : 46, surImage: true) { modele.lecture.appui(faire) } }
    /// Debout, en bas à droite de l’image.
    private var pleinEcran: some View { bouton("arrow.up.left.and.arrow.down.right", "Plein écran") { modele.lecture.tourner() } }

    private var milieu: some View {
        let l = modele.lecture, s = l.seance
        return HStack(spacing: debout ? 34 : 54) {
            if s.enDirect { cote("backward.end.fill", "Chaîne précédente") { l.zapper(-1) } } else { cote("gobackward.10", "Reculer de 10 secondes") { s.sauter(-10) } }
            Button { l.appui { s.basculer(); toucher() } } label: {
                Group {
                    if s.phase == .chargement, s.joue { ProgressView().controlSize(.large).tint(.white) } else { Image(systemName: s.phase == .fin ? "arrow.counterclockwise" : s.joue ? "pause.fill" : "play.fill").font(.system(size: debout ? 28 : 38, weight: .medium)).contentTransition(.identity) }
                }
                .frame(width: debout ? 64 : 88, height: debout ? 64 : 88).contentShape(.circle)
            }
            .buttonStyle(.plain).glassEffect(.surImage, in: .circle).accessibilityLabel(s.joue ? "Pause" : "Lecture")
            if s.enDirect { cote("forward.end.fill", "Chaîne suivante") { l.zapper(1) } } else { cote("goforward.10", "Avancer de 10 secondes") { s.sauter(10) } }
        }
    }
    private func cote(_ icone: String, _ nom: String, _ faire: @escaping () -> Void) -> some View {
        Button { modele.lecture.appui { faire(); toucher() } } label: { Image(systemName: icone).font(.system(size: debout ? 20 : 27, weight: .medium)).frame(width: debout ? 48 : 62, height: debout ? 48 : 62).contentShape(.circle) }
            .buttonStyle(.plain).glassEffect(.surImage, in: .circle).accessibilityLabel(nom)
    }

    // MARK: Film

    private var basFilm: some View {
        let l = modele.lecture, s = l.seance, p = glisse ?? s.position
        return VStack(alignment: .leading, spacing: debout ? 4 : 0) {
            HStack {
                Spacer()
                // Pendant le générique.
                if let r = s.media?.suivant, s.duree > 0, s.duree - s.position < 45, s.phase == .lecture {
                    Button { l.appui(l.passerAuSuivant) } label: { Label("S\(r.saison ?? 1) É\(r.numero ?? 1)", systemImage: "forward.end.fill").font(.velvo(debout ? 15 : 17, .demi)).foregroundStyle(Teinte.encre).padding(.horizontal, debout ? 15 : 20).frame(height: debout ? 38 : 46).background(.white, in: .capsule) }.buttonStyle(Appui()).accessibilityLabel("Épisode suivant")
                }
            }
            HStack(spacing: debout ? 9 : 14) {
                Text(Temps.minutage(p)).frame(minWidth: debout ? 40 : 52, alignment: .leading)
                Frise(position: s.position, duree: s.duree, charge: s.charge, glisse: $glisse) { s.aller($0) }
                Text(s.duree > 0 ? Temps.minutage(p - s.duree) : "").frame(minWidth: debout ? 46 : 58, alignment: .trailing)
                if debout { pleinEcran }
            }
            .font(.velvo(debout ? 13 : 15, .moyen)).monospacedDigit()
            if !debout { BoutonsVideo(debout: false).equatable() }
        }
    }

    // MARK: Direct

    private var basDebout: some View {
        let s = modele.lecture.seance
        return HStack(spacing: 8) {
            Circle().fill(s.joue ? Teinte.rouge : .white.opacity(0.5)).frame(width: 8, height: 8)
            Text("En direct").font(.velvo(15, .demi))
            Spacer(minLength: 8)
            if !s.joue, s.phase == .lecture { pilule("Revenir au direct", "dot.radiowaves.left.and.right") { s.versDirect() } }
            pleinEcran
        }
        .padding(.leading, 4)
    }
    private var basDirect: some View {
        let l = modele.lecture, s = l.seance, c = l.chaineEnCours
        let programmes = modele.guide.de(c), p = programmes.enCours(modele.maintenant), apres = programmes.suivant(modele.maintenant)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 16) {
                if let c { TuileLogo(adresse: c.logo, nom: c.nom, largeur: 104, hauteur: 64) }
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Circle().fill(s.joue ? Teinte.rouge : .white.opacity(0.5)).frame(width: 8, height: 8)
                        Text(p?.titre ?? "En direct").font(.velvo(19, .demi)).lineLimit(1)
                    }
                    if let p {
                        HStack(spacing: 10) {
                            Text(Temps.heure(p.debut))
                            BarreAvancee(part: modele.maintenant.timeIntervalSince(p.debut) / max(1, p.duree), couleur: Teinte.rouge).frame(maxWidth: 260)
                            Text(Temps.heure(p.fin))
                        }
                        .font(.velvo(14)).foregroundStyle(.white.opacity(0.85))
                    }
                    if let apres { Text("Ensuite, \(apres.titre)").font(.velvo(15)).foregroundStyle(.white.opacity(0.75)).lineLimit(1) }
                }
                Spacer(minLength: 12)
                if !s.joue, s.phase == .lecture { pilule("Revenir au direct", "dot.radiowaves.left.and.right") { s.versDirect() } }
            }
            HStack(spacing: 8) {
                pilule("Chaînes", "list.bullet") { withAnimation(.snappy) { chaines = true } }
                BoutonsVideo(debout: false).equatable()
            }
        }
        .padding(.bottom, 6)
    }
    private func pilule(_ nom: String, _ icone: String, _ faire: @escaping () -> Void) -> some View {
        Button { modele.lecture.appui { faire(); toucher() } } label: { Label(nom, systemImage: icone).font(.velvo(15, .demi)).padding(.horizontal, 14).frame(height: 44).contentShape(.capsule) }.buttonStyle(.plain).glassEffect(.surImage, in: .capsule).fixedSize()
    }
}

/// Où l’on en est : glisser déplace, toucher saute.
struct Frise: View {
    let position: Double, duree: Double
    var charge = 0.0
    @Binding var glisse: Double?
    let aller: (Double) -> Void
    @State private var depart = 0.0

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, d = max(1, duree), p = min(1, max(0, (glisse ?? position) / d))
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Rectangle().fill(.white.opacity(0.25)).frame(width: w * min(1, max(0, charge / d)))
                Rectangle().fill(.white).frame(width: w * p)
            }
            .clipShape(.capsule).frame(height: glisse == nil ? 6 : 12).frame(maxHeight: .infinity)
            .overlay(alignment: .topLeading) { if let glisse { Text(Temps.minutage(glisse)).font(.velvo(24, .gras)).monospacedDigit().fixedSize().frame(width: 120).offset(x: min(max(w * p - 60, 0), w - 120), y: -26) } }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    guard duree > 0 else { return }
                    if glisse == nil {
                        // Vers le bas, le doigt range la vidéo.
                        if abs(v.translation.width) < 4 || abs(v.translation.height) > abs(v.translation.width) { return }
                        depart = position
                    }
                    glisse = min(duree, max(0, depart + v.translation.width / w * duree))
                }
                .onEnded { v in
                    guard duree > 0, glisse != nil || abs(v.translation.height) < 14 else { return }
                    aller(glisse ?? v.location.x / w * duree)
                    glisse = nil
                })
        }
        .frame(height: 44).animation(.snappy(duration: 0.2), value: glisse == nil)
        .accessibilityElement().accessibilityLabel("Position").accessibilityValue(Temps.minutage(position)).accessibilityIdentifier("frise")
        .accessibilityAdjustableAction { aller(position + ($0 == .increment ? 30 : -30)) }
    }
}

// MARK: - Rangée en bas

/// La vidéo rangée en bas : ce qui passe, et de quoi la rouvrir, la mettre en pause ou l’arrêter. Le lecteur pose son image à gauche.
private struct BarreReduite: View {
    /// L’épisode suivant part tout seul.
    let enchaine: Bool
    @Environment(Modele.self) private var modele
    /// Le temps que la barre s’efface, elle garde son titre.
    @State private var dernier: Media?

    var body: some View {
        let l = modele.lecture, s = l.seance, m = s.media ?? dernier
        HStack(spacing: 0) {
            Button { l.appui(l.agrandir) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(m?.titre ?? "").font(.velvo(15, .demi))
                    if let d = detail(m) { Text(d).font(.velvo(13)).foregroundStyle(Teinte.secondaire) }
                }
                .lineLimit(1).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.leading, Lecteur.Barre.image + 12).contentShape(.rect)
            }
            .accessibilityLabel("Agrandir la vidéo, \(m?.titre ?? "")").accessibilityValue(detail(m) ?? "")
            Button { l.appui(s.basculer) } label: {
                Group {
                    if s.phase == .chargement, s.joue { ProgressView().tint(.white) } else { Image(systemName: icone(s)).font(.system(size: 19, weight: .medium)).contentTransition(.identity) }
                }
                .frame(width: 46).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .accessibilityLabel(s.phase == .panne ? "Réessayer" : s.phase == .fin ? "Revoir" : s.joue ? "Pause" : "Lecture")
            Button { l.appui(l.retirer) } label: { Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).frame(width: 46).frame(maxHeight: .infinity).contentShape(.rect) }
                .accessibilityLabel("Arrêter la vidéo")
        }
        .buttonStyle(.plain).foregroundStyle(.white).dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .overlay(alignment: .bottom) { if let a = avancee { BarreAvancee(part: a.part, couleur: a.couleur).padding(.leading, Lecteur.Barre.image + 12).padding(.trailing, 16).padding(.bottom, 4).allowsHitTesting(false) } }
        .glassEffect(.regular.tint(Teinte.barre.opacity(0.7)), in: .rect(cornerRadius: Lecteur.Barre.rayon, style: .continuous))
        .onChange(of: s.media, initial: true) { if let m = s.media { dernier = m } }
    }

    private func icone(_ s: Seance) -> String {
        switch s.phase {
        case .panne: "arrow.clockwise"
        case .fin: "arrow.counterclockwise"
        default: s.joue ? "pause.fill" : "play.fill"
        }
    }
    private func detail(_ m: Media?) -> String? {
        let l = modele.lecture, s = l.seance
        if s.phase == .panne { return s.panne?.titre }
        if s.phase == .fin, enchaine, s.media?.suivant != nil { return "L’épisode suivant arrive" }
        if s.enDirect { return modele.guide.enCours(l.chaineEnCours)?.titre ?? "En direct" }
        if let t = m?.sousTitre { return t }
        return s.duree > 0 ? Temps.reste(s.position, s.duree).majuscule : nil
    }
    /// Le chemin déjà fait, dans le film ou dans ce qui passe sur la chaîne.
    private var avancee: (part: Double, couleur: Color)? {
        let l = modele.lecture, s = l.seance
        if !s.enDirect { return s.duree > 0 ? (part: s.position / s.duree, couleur: Color.white) : nil }
        guard let p = modele.guide.enCours(l.chaineEnCours) else { return nil }
        return (part: modele.maintenant.timeIntervalSince(p.debut) / max(1, p.duree), couleur: Teinte.rouge)
    }
}

// MARK: - Fin et panne

/// À la fin d’un épisode : le suivant démarre tout seul, sauf si on l’arrête.
private struct Suivant: View {
    let r: Repere, debout: Bool
    let lire: () -> Void, arreter: () -> Void
    @Environment(Modele.self) private var modele
    @State private var reste = 8

    var body: some View {
        let l = modele.lecture
        HStack(spacing: debout ? 16 : 34) {
            Button { l.appui(lire) } label: {
                Fond(adresse: r.image, taille: .affiche, cote: 380).background(Teinte.de(r.titre)).frame(width: debout ? 150 : 330, height: debout ? 85 : 186)
                    .overlay { Image(systemName: "play.fill").font(.system(size: debout ? 17 : 26)).frame(width: debout ? 42 : 66, height: debout ? 42 : 66).background(.black.opacity(0.45), in: .circle) }.clipShape(.rect(cornerRadius: debout ? 12 : 20))
            }
            .buttonStyle(Appui()).accessibilityLabel("Lire l’épisode suivant")
            VStack(alignment: .leading, spacing: debout ? 3 : 5) {
                Text("Épisode suivant dans \(max(1, reste)) s").font(.velvo(debout ? 13 : 16)).monospacedDigit().foregroundStyle(Teinte.secondaire)
                Text(r.titreEpisode ?? "Épisode \(r.numero ?? 1)").font(.velvo(debout ? 17 : 25, .gras)).tracking(-0.5).lineLimit(debout ? 1 : 2)
                if !debout { Text("\(r.titre), saison \(r.saison ?? 1), épisode \(r.numero ?? 1)").font(.velvo(16)).foregroundStyle(Teinte.secondaire) }
                HStack(spacing: debout ? 8 : 12) {
                    Button("Lire") { l.appui(lire) }.buttonStyle(BoutonPlein(hauteur: debout ? 44 : 54)).frame(width: debout ? 88 : 130)
                    Button("Arrêter") { l.appui(arreter) }.font(.velvo(debout ? 16 : 18, .demi)).buttonStyle(.plain).padding(.horizontal, debout ? 18 : 24).frame(height: debout ? 44 : 54).background(.white.opacity(0.16), in: .capsule)
                }
                .padding(.top, debout ? 8 : 14)
            }
            .frame(width: debout ? 215 : 340, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background { Color(red: 0.05, green: 0.055, blue: 0.067).ignoresSafeArea(edges: debout ? [] : .all) }.transition(.opacity)
        .task {
            while reste > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                reste -= 1
            }
            lire()
        }
    }
}

private struct PanneLecture: View {
    let p: Panne, debout: Bool
    @Environment(Modele.self) private var modele

    var body: some View {
        let l = modele.lecture, s = l.seance
        VStack(spacing: debout ? 5 : 10) {
            Text(p.titre).font(.velvo(debout ? 18 : 25, .gras)).tracking(-0.4).multilineTextAlignment(.center)
            Text(p.detail).font(.velvo(debout ? 14 : 17)).foregroundStyle(Teinte.secondaire).multilineTextAlignment(.center).frame(maxWidth: 440)
            HStack(spacing: debout ? 8 : 12) {
                if !p.definitive { Button("Réessayer") { l.appui(s.reessayer) }.buttonStyle(BoutonPlein(hauteur: debout ? 44 : 54)).frame(width: debout ? 128 : 170) }
                if s.enDirect { Button("Chaîne suivante") { l.appui { l.zapper(1) } }.font(.velvo(debout ? 16 : 18, .demi)).buttonStyle(.plain).padding(.horizontal, debout ? 18 : 24).frame(height: debout ? 44 : 54).background(.white.opacity(0.16), in: .capsule) }
            }
            .padding(.top, debout ? 6 : 14)
        }
        .padding(.horizontal, 24).padding(.top, debout ? 30 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background { Color.black.opacity(0.7).ignoresSafeArea(edges: debout ? [] : .all) }
    }
}
