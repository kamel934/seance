import SwiftUI
import VelvoCoeur

/// Le lecteur : couché, il prend tout l’écran ; debout, l’image est en haut et la suite dessous.
struct Lecteur: View {
    @Environment(Modele.self) private var modele
    @State private var visibles = true
    @State private var attente: Task<Void, Never>?
    @State private var remplir = false
    @State private var panneau: Panneau?
    @State private var televiseurs = false
    @State private var glisse: Double?
    @State private var saut: Saut?
    @State private var sansSuite = false
    /// L’écran a déjà pris le sens voulu.
    @State private var pose = false

    enum Panneau { case chaines, reglages }
    private struct Saut: Equatable { var secondes: Double, n: Int }

    var body: some View {
        let l = modele.lecture, s = l.seance, enVa = l.sEnVa, couche = l.couche
        GeometryReader { g in
            let droit = g.size.height >= g.size.width
            // À l’ouverture, l’écran est encore debout : on ne montre pas une mise en page qu’il va quitter aussitôt.
            let debout = droit && !enVa && (pose || !couche)
            VStack(spacing: 0) {
                ecran(debout).frame(height: debout ? (g.size.width * 9 / 16).rounded() : nil)
                if debout { SousImage(panneau: $panneau) }
            }
            .onChange(of: droit, initial: true) { if droit != l.couche { pose = true } }
        }
        .background(.black)
        .statusBarHidden(l.couche).persistentSystemOverlays(visibles || !l.couche ? .automatic : .hidden)
        .onAppear {
            DelegueAppli.tourner(paysage: l.couche)
            UIApplication.shared.isIdleTimerDisabled = true
            retarder()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in l.pivoter() }
        .onChange(of: l.couche) {
            panneau = nil
            montrer()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            attente?.cancel()
        }
        .onChange(of: s.media?.cle) { (sansSuite, glisse) = (false, nil); montrer() }
        .onChange(of: s.joue) { UIApplication.shared.isIdleTimerDisabled = s.joue; montrer() }
        .onChange(of: s.phase) { retarder() }
        .onChange(of: panneau) { retarder() }
        .onChange(of: glisse) { retarder() }
        .onChange(of: hauteurCommandes, initial: true) { l.vlc.monterSousTitres(de: hauteurCommandes) }
        .sheet(isPresented: $televiseurs) { ChoixTele(media: s.media) }
        .preferredColorScheme(.dark)
    }

    /// L’image, et tout ce qui se pose dessus.
    private func ecran(_ debout: Bool) -> some View {
        let l = modele.lecture, s = l.seance, bords: Edge.Set = debout ? [] : .all
        let ouvert = debout ? nil : panneau
        return ZStack {
            Group { if s.essai?.moteur == .vlc { VueVLC(pilote: l.vlc, remplir: remplir && !debout) } else { VueApple(pilote: l.apple, remplir: remplir && !debout) } }.ignoresSafeArea(edges: bords)
            if s.surTele { surAirPlay.ignoresSafeArea(edges: bords) }
            gestes.ignoresSafeArea(edges: bords)
            if let saut { voileSaut(saut, debout ? 180 : 320).ignoresSafeArea(edges: bords) }
            if s.phase == .chargement, glisse == nil, !visibles || ouvert != nil { ProgressView().controlSize(.large).tint(.white).allowsHitTesting(false) }
            if s.phase == .panne, let p = s.panne { PanneLecture(p: p, debout: debout) } else if s.phase == .fin, let r = s.media?.suivant, !sansSuite { Suivant(r: r, debout: debout) { l.passerAuSuivant() } arreter: { withAnimation { sansSuite = true } } }
            if ouvert == nil, visibles || s.phase == .panne { Commandes(debout: debout, panneau: $panneau, televiseurs: $televiseurs, glisse: $glisse, remplir: $remplir, toucher: retarder).transition(.opacity) }
            if let ouvert { volet(ouvert) }
            if l.sEnVa { Color.black.ignoresSafeArea() }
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

    /// Un volet couvre un bord de l’image. Debout, il est dessous et ne gêne rien.
    private var voletOuvert: Bool { panneau != nil && modele.lecture.couche }

    /// Ce que les commandes prennent en bas de l’image : les sous-titres passent au-dessus.
    private var hauteurCommandes: CGFloat {
        if !visibles || voletOuvert { return 0 }
        return !modele.lecture.couche ? 44 : modele.lecture.seance.enDirect ? 84 : 48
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
            let s = modele.lecture.seance
            if Task.isCancelled || voletOuvert || glisse != nil || televiseurs || !s.joue || s.phase != .lecture || UIAccessibility.isVoiceOverRunning { return }
            withAnimation(.easeIn(duration: 0.35)) { visibles = false }
        }
    }

    // MARK: Gestes

    private var gestes: some View {
        let l = modele.lecture, direct = l.seance.enDirect
        return GeometryReader { g in
            Color.clear.contentShape(.rect)
                .gesture(SpatialTapGesture(count: 2).exclusively(before: SpatialTapGesture()).onEnded { v in
                    switch v {
                    case let .first(t): if direct { basculer() } else { sauter(t.location.x, g.size.width) }
                    // Pendant un saut, chaque nouvelle touche ajoute dix secondes.
                    case let .second(t): if saut != nil { sauter(t.location.x, g.size.width) } else { basculer() }
                    }
                })
                .simultaneousGesture(MagnifyGesture().onEnded { v in if l.couche { withAnimation(.smooth(duration: 0.3)) { remplir = v.magnification > 1 } } })
                .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
                    let y = v.translation.height
                    guard abs(y) > 60, abs(y) > abs(v.translation.width) * 1.5 else { return }
                    if direct { l.zapper(y < 0 ? 1 : -1) } else if y > 90 { l.fermer() }
                })
        }
        .accessibilityElement().accessibilityLabel("Vidéo").accessibilityHint("Affiche ou masque les commandes").accessibilityAddTraits(.isButton).accessibilityAction { basculer() }.accessibilityIdentifier("video")
        .sensoryFeedback(.impact(weight: .light), trigger: saut?.n)
        .sensoryFeedback(.selection, trigger: l.seance.enDirect ? l.seance.media?.cle : nil)
    }

    private func basculer() {
        if voletOuvert { return withAnimation(.snappy) { panneau = nil } }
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

    // MARK: Volets

    @ViewBuilder private func volet(_ p: Panneau) -> some View {
        HStack(spacing: 0) {
            if p == .reglages { Spacer(minLength: 0) }
            Group { if p == .chaines { VoletChaines { withAnimation(.snappy) { panneau = nil } } } else { VoletReglages() } }
                .frame(width: p == .chaines ? 390 : 360).frame(maxHeight: .infinity)
                .background { Color.black.opacity(0.5).background(.ultraThinMaterial).ignoresSafeArea() }
            if p == .chaines { Spacer(minLength: 0) }
        }
        .transition(.move(edge: p == .chaines ? .leading : .trailing))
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
    @Binding var panneau: Lecteur.Panneau?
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
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom).frame(height: debout ? 90 : 190)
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
                    // Debout, les réglages d’un film sont déjà sous l’image.
                    if !debout || s.enDirect || s.media?.genre == .episode { bouton("slider.horizontal.3", "Réglages de la vidéo") { withAnimation(.snappy) { panneau = debout && panneau != nil ? nil : .reglages } } }
                }
            }
        }
    }
    private func bouton(_ icone: String, _ nom: String, _ faire: @escaping () -> Void) -> some View { BoutonRond(icone: icone, nom: nom, taille: debout ? 44 : 46, surImage: true, action: faire) }
    /// Debout, en bas à droite de l’image.
    private var pleinEcran: some View { bouton("arrow.up.left.and.arrow.down.right", "Plein écran") { modele.lecture.tourner() } }

    private var milieu: some View {
        let l = modele.lecture, s = l.seance
        return HStack(spacing: debout ? 34 : 54) {
            if s.enDirect { cote("backward.end.fill", "Chaîne précédente") { l.zapper(-1) } } else { cote("gobackward.10", "Reculer de 10 secondes") { s.sauter(-10) } }
            Button { s.basculer(); toucher() } label: {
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
        Button { faire(); toucher() } label: { Image(systemName: icone).font(.system(size: debout ? 20 : 27, weight: .medium)).frame(width: debout ? 48 : 62, height: debout ? 48 : 62).contentShape(.circle) }
            .buttonStyle(.plain).glassEffect(.surImage, in: .circle).accessibilityLabel(nom)
    }

    // MARK: Film

    private var basFilm: some View {
        let l = modele.lecture, s = l.seance, p = glisse ?? s.position
        return VStack(spacing: 4) {
            HStack {
                Spacer()
                // Pendant le générique.
                if let r = s.media?.suivant, s.duree > 0, s.duree - s.position < 45, s.phase == .lecture {
                    Button { l.passerAuSuivant() } label: { Label("S\(r.saison ?? 1) É\(r.numero ?? 1)", systemImage: "forward.end.fill").font(.velvo(debout ? 15 : 17, .demi)).foregroundStyle(Teinte.encre).padding(.horizontal, debout ? 15 : 20).frame(height: debout ? 38 : 46).background(.white, in: .capsule) }.buttonStyle(Appui()).accessibilityLabel("Épisode suivant")
                }
            }
            HStack(spacing: debout ? 9 : 14) {
                Text(Temps.minutage(p)).frame(minWidth: debout ? 40 : 52, alignment: .leading)
                Frise(position: s.position, duree: s.duree, charge: s.charge, glisse: $glisse) { s.aller($0) }
                Text(s.duree > 0 ? Temps.minutage(p - s.duree) : "").frame(minWidth: debout ? 46 : 58, alignment: .trailing)
                if debout { pleinEcran }
            }
            .font(.velvo(debout ? 13 : 15, .moyen)).monospacedDigit()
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
        return HStack(alignment: .bottom, spacing: 16) {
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
            pilule("Chaînes", "list.bullet") { withAnimation(.snappy) { panneau = .chaines } }
        }
        .padding(.bottom, 6)
    }
    private func pilule(_ nom: String, _ icone: String, _ faire: @escaping () -> Void) -> some View {
        Button { faire(); toucher() } label: { Label(nom, systemImage: icone).font(.velvo(debout ? 15 : 17, .demi)).padding(.horizontal, debout ? 13 : 18).frame(height: debout ? 44 : 48).contentShape(.capsule) }.buttonStyle(.plain).glassEffect(.surImage, in: .capsule).fixedSize()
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
                        if abs(v.translation.width) < 4 { return }
                        depart = position
                    }
                    glisse = min(duree, max(0, depart + v.translation.width / w * duree))
                }
                .onEnded { v in
                    guard duree > 0 else { return }
                    aller(glisse ?? v.location.x / w * duree)
                    glisse = nil
                })
        }
        .frame(height: 44).animation(.snappy(duration: 0.2), value: glisse == nil)
        .accessibilityElement().accessibilityLabel("Position").accessibilityValue(Temps.minutage(position)).accessibilityIdentifier("frise")
        .accessibilityAdjustableAction { aller(position + ($0 == .increment ? 30 : -30)) }
    }
}

// MARK: - Fin et panne

/// À la fin d’un épisode : le suivant démarre tout seul, sauf si on l’arrête.
private struct Suivant: View {
    let r: Repere, debout: Bool
    let lire: () -> Void, arreter: () -> Void
    @State private var reste = 8

    var body: some View {
        HStack(spacing: debout ? 16 : 34) {
            Button(action: lire) {
                Fond(adresse: r.image, taille: .affiche, cote: 380).background(Teinte.de(r.titre)).frame(width: debout ? 150 : 330, height: debout ? 85 : 186)
                    .overlay { Image(systemName: "play.fill").font(.system(size: debout ? 17 : 26)).frame(width: debout ? 42 : 66, height: debout ? 42 : 66).background(.black.opacity(0.45), in: .circle) }.clipShape(.rect(cornerRadius: debout ? 12 : 20))
            }
            .buttonStyle(Appui()).accessibilityLabel("Lire l’épisode suivant")
            VStack(alignment: .leading, spacing: debout ? 3 : 5) {
                Text("Épisode suivant dans \(max(1, reste)) s").font(.velvo(debout ? 13 : 16)).monospacedDigit().foregroundStyle(Teinte.secondaire)
                Text(r.titreEpisode ?? "Épisode \(r.numero ?? 1)").font(.velvo(debout ? 17 : 25, .gras)).tracking(-0.5).lineLimit(debout ? 1 : 2)
                if !debout { Text("\(r.titre), saison \(r.saison ?? 1), épisode \(r.numero ?? 1)").font(.velvo(16)).foregroundStyle(Teinte.secondaire) }
                HStack(spacing: debout ? 8 : 12) {
                    Button("Lire", action: lire).buttonStyle(BoutonPlein(hauteur: debout ? 44 : 54)).frame(width: debout ? 88 : 130)
                    Button("Arrêter", action: arreter).font(.velvo(debout ? 16 : 18, .demi)).buttonStyle(.plain).padding(.horizontal, debout ? 18 : 24).frame(height: debout ? 44 : 54).background(.white.opacity(0.16), in: .capsule)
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
        let s = modele.lecture.seance
        VStack(spacing: debout ? 5 : 10) {
            Text(p.titre).font(.velvo(debout ? 18 : 25, .gras)).tracking(-0.4).multilineTextAlignment(.center)
            Text(p.detail).font(.velvo(debout ? 14 : 17)).foregroundStyle(Teinte.secondaire).multilineTextAlignment(.center).frame(maxWidth: 440)
            HStack(spacing: debout ? 8 : 12) {
                if !p.definitive { Button("Réessayer") { s.reessayer() }.buttonStyle(BoutonPlein(hauteur: debout ? 44 : 54)).frame(width: debout ? 128 : 170) }
                if s.enDirect { Button("Chaîne suivante") { modele.lecture.zapper(1) }.font(.velvo(debout ? 16 : 18, .demi)).buttonStyle(.plain).padding(.horizontal, debout ? 18 : 24).frame(height: debout ? 44 : 54).background(.white.opacity(0.16), in: .capsule) }
            }
            .padding(.top, debout ? 6 : 14)
        }
        .padding(.horizontal, 24).padding(.top, debout ? 30 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background { Color.black.opacity(0.7).ignoresSafeArea(edges: debout ? [] : .all) }
    }
}
