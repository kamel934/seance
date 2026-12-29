import SwiftUI
import VelvoCoeur

/// Le lecteur, couché, sur tout l’écran.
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

    enum Panneau { case chaines, reglages }
    private struct Saut: Equatable { var secondes: Double, n: Int }

    var body: some View {
        let l = modele.lecture, s = l.seance
        ZStack {
            Color.black.ignoresSafeArea()
            Group { if s.essai?.moteur == .vlc { VueVLC(pilote: l.vlc, remplir: remplir) } else { VueApple(pilote: l.apple, remplir: remplir) } }.ignoresSafeArea()
            if s.surTele { surAirPlay }
            gestes
            if let saut { voileSaut(saut) }
            if s.phase == .chargement, glisse == nil, !visibles || panneau != nil { ProgressView().controlSize(.large).tint(.white).allowsHitTesting(false) }
            if s.phase == .panne, let p = s.panne { PanneLecture(p: p) } else if s.phase == .fin, let r = s.media?.suivant, !sansSuite { Suivant(r: r) { l.passerAuSuivant() } arreter: { withAnimation { sansSuite = true } } }
            if panneau == nil, visibles || s.phase == .panne { Commandes(panneau: $panneau, televiseurs: $televiseurs, glisse: $glisse, remplir: $remplir, toucher: retarder).transition(.opacity) }
            if let panneau { volet(panneau) }
            if l.sEnVa { Color.black.ignoresSafeArea() }
        }
        .statusBarHidden().persistentSystemOverlays(visibles ? .automatic : .hidden)
        .onAppear {
            DelegueAppli.tourner(paysage: true)
            UIApplication.shared.isIdleTimerDisabled = true
            retarder()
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
        .onChange(of: visibles && panneau == nil, initial: true) { placerSousTitres() }
        .sheet(isPresented: $televiseurs) { ChoixTele(media: s.media) }
        .preferredColorScheme(.dark)
    }

    // MARK: Commandes visibles

    private static let patience: Double = {
        #if DEBUG
        // Le robot des essais est lent : les commandes l’attendent.
        if let s = ProcessInfo.processInfo.environment["VELVO_PATIENCE"].flatMap(Double.init) { return s }
        #endif
        return 4
    }()

    /// Les commandes prennent le bas de l’écran : les sous-titres passent au-dessus.
    private func placerSousTitres() {
        let l = modele.lecture
        l.vlc.monterSousTitres(de: !visibles || panneau != nil ? 0 : l.seance.enDirect ? 84 : 48)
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
            if Task.isCancelled || panneau != nil || glisse != nil || televiseurs || !s.joue || s.phase != .lecture || UIAccessibility.isVoiceOverRunning { return }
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
                .simultaneousGesture(MagnifyGesture().onEnded { v in withAnimation(.smooth(duration: 0.3)) { remplir = v.magnification > 1 } })
                .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
                    let y = v.translation.height
                    guard abs(y) > 60, abs(y) > abs(v.translation.width) * 1.5 else { return }
                    if direct { l.zapper(y < 0 ? 1 : -1) } else if y > 90 { l.fermer() }
                })
        }
        .ignoresSafeArea()
        .accessibilityElement().accessibilityLabel("Vidéo").accessibilityHint("Affiche ou masque les commandes").accessibilityAddTraits(.isButton).accessibilityAction { basculer() }.accessibilityIdentifier("video")
        .sensoryFeedback(.impact(weight: .light), trigger: saut?.n)
        .sensoryFeedback(.selection, trigger: l.seance.enDirect ? l.seance.media?.cle : nil)
    }

    private func basculer() {
        if panneau != nil { return withAnimation(.snappy) { panneau = nil } }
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

    private func voileSaut(_ s: Saut) -> some View {
        let avant = s.secondes > 0
        return HStack {
            if avant { Spacer() }
            VStack(spacing: 8) {
                Image(systemName: avant ? "forward.fill" : "backward.fill").font(.system(size: 30))
                Text("\(Int(abs(s.secondes))) secondes").font(.velvo(17, .demi)).monospacedDigit().contentTransition(.numericText())
            }
            .frame(width: 320).frame(maxHeight: .infinity)
            .background { LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: avant ? .trailing : .leading, endPoint: avant ? .leading : .trailing) }
            if !avant { Spacer() }
        }
        .ignoresSafeArea().allowsHitTesting(false).transition(.opacity)
    }

    // MARK: Volets

    @ViewBuilder private func volet(_ p: Panneau) -> some View {
        HStack(spacing: 0) {
            if p == .reglages { Spacer(minLength: 0) }
            Group { if p == .chaines { VoletChaines { withAnimation(.snappy) { panneau = nil } } } else { VoletReglages() } }
                .frame(width: p == .chaines ? 420 : 380).frame(maxHeight: .infinity)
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
        .foregroundStyle(.white.opacity(0.9)).frame(maxWidth: .infinity, maxHeight: .infinity).background(.black).ignoresSafeArea()
    }
}

// MARK: - Commandes

private struct Commandes: View {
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
                LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom).frame(height: 130)
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom).frame(height: 190)
            }
            .ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: 0) {
                haut
                Spacer()
                if s.enDirect { basDirect } else { basFilm }
            }
            .padding(.top, 14).padding(.bottom, 6)
            if s.phase != .panne, s.phase != .fin || s.media?.suivant == nil { milieu }
        }
        .foregroundStyle(.white)
    }

    private var haut: some View {
        let l = modele.lecture, s = l.seance
        return HStack(spacing: 14) {
            BoutonRond(icone: "xmark", nom: "Fermer", taille: 46, surImage: true) { l.fermer() }
            VStack(alignment: .leading, spacing: 1) {
                Text(s.media?.titre ?? "").font(.velvo(20, .demi)).lineLimit(1)
                if let t = s.media?.sousTitre { Text(t).font(.velvo(15)).foregroundStyle(.white.opacity(0.8)).lineLimit(1) }
            }
            Spacer(minLength: 20)
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    if s.phase == .lecture { BoutonRond(icone: "pip.enter", nom: "Petite fenêtre", taille: 46, surImage: true) { l.rapetisser() } }
                    BoutonRond(icone: remplir ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", nom: remplir ? "Image entière" : "Remplir l’écran", taille: 46, surImage: true) { withAnimation(.smooth(duration: 0.3)) { remplir.toggle() }; toucher() }
                    BoutonRond(icone: "airplay.video", nom: "Sur la télé", taille: 46, surImage: true) { televiseurs = true }
                    BoutonRond(icone: "slider.horizontal.3", nom: "Réglages de la vidéo", taille: 46, surImage: true) { withAnimation(.snappy) { panneau = .reglages } }
                }
            }
        }
    }

    private var milieu: some View {
        let l = modele.lecture, s = l.seance
        return HStack(spacing: 54) {
            if s.enDirect { cote("backward.end.fill", "Chaîne précédente") { l.zapper(-1) } } else { cote("gobackward.10", "Reculer de 10 secondes") { s.sauter(-10) } }
            Button { s.basculer(); toucher() } label: {
                Group {
                    if s.phase == .chargement, s.joue { ProgressView().controlSize(.large).tint(.white) } else { Image(systemName: s.phase == .fin ? "arrow.counterclockwise" : s.joue ? "pause.fill" : "play.fill").font(.system(size: 38, weight: .medium)).contentTransition(.identity) }
                }
                .frame(width: 88, height: 88).contentShape(.circle)
            }
            .buttonStyle(.plain).glassEffect(.surImage, in: .circle).accessibilityLabel(s.joue ? "Pause" : "Lecture")
            if s.enDirect { cote("forward.end.fill", "Chaîne suivante") { l.zapper(1) } } else { cote("goforward.10", "Avancer de 10 secondes") { s.sauter(10) } }
        }
    }
    private func cote(_ icone: String, _ nom: String, _ faire: @escaping () -> Void) -> some View {
        Button { faire(); toucher() } label: { Image(systemName: icone).font(.system(size: 27, weight: .medium)).frame(width: 62, height: 62).contentShape(.circle) }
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
                    Button { l.passerAuSuivant() } label: { Label("S\(r.saison ?? 1) É\(r.numero ?? 1)", systemImage: "forward.end.fill").font(.velvo(17, .demi)).foregroundStyle(Teinte.encre).padding(.horizontal, 20).frame(height: 46).background(.white, in: .capsule) }.buttonStyle(Appui()).accessibilityLabel("Épisode suivant")
                }
            }
            HStack(spacing: 14) {
                Text(Temps.minutage(p)).frame(minWidth: 52, alignment: .leading)
                Frise(position: s.position, duree: s.duree, charge: s.charge, glisse: $glisse) { s.aller($0) }
                Text(s.duree > 0 ? Temps.minutage(p - s.duree) : "").frame(minWidth: 58, alignment: .trailing)
            }
            .font(.velvo(15, .moyen)).monospacedDigit()
        }
    }

    // MARK: Direct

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
        Button { faire(); toucher() } label: { Label(nom, systemImage: icone).font(.velvo(17, .demi)).padding(.horizontal, 18).frame(height: 48).contentShape(.capsule) }.buttonStyle(.plain).glassEffect(.surImage, in: .capsule).fixedSize()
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
    let r: Repere
    let lire: () -> Void, arreter: () -> Void
    @State private var reste = 8

    var body: some View {
        HStack(spacing: 34) {
            Button(action: lire) {
                Fond(adresse: r.image, taille: .affiche, cote: 380).background(Teinte.de(r.titre)).frame(width: 330, height: 186)
                    .overlay { Image(systemName: "play.fill").font(.system(size: 26)).frame(width: 66, height: 66).background(.black.opacity(0.45), in: .circle) }.clipShape(.rect(cornerRadius: 20))
            }
            .buttonStyle(Appui()).accessibilityLabel("Lire l’épisode suivant")
            VStack(alignment: .leading, spacing: 5) {
                Text("Épisode suivant dans \(max(1, reste)) s").font(.velvo(16)).monospacedDigit().foregroundStyle(Teinte.secondaire)
                Text(r.titreEpisode ?? "Épisode \(r.numero ?? 1)").font(.velvo(25, .gras)).tracking(-0.5).lineLimit(2)
                Text("\(r.titre), saison \(r.saison ?? 1), épisode \(r.numero ?? 1)").font(.velvo(16)).foregroundStyle(Teinte.secondaire)
                HStack(spacing: 12) {
                    Button("Lire", action: lire).buttonStyle(BoutonPlein()).frame(width: 130)
                    Button("Arrêter", action: arreter).font(.velvo(18, .demi)).buttonStyle(.plain).padding(.horizontal, 24).frame(height: 54).background(.white.opacity(0.16), in: .capsule)
                }
                .padding(.top, 14)
            }
            .frame(width: 340, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background { Color(red: 0.05, green: 0.055, blue: 0.067).ignoresSafeArea() }.transition(.opacity)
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
    let p: Panne
    @Environment(Modele.self) private var modele

    var body: some View {
        let s = modele.lecture.seance
        VStack(spacing: 10) {
            Text(p.titre).font(.velvo(25, .gras)).tracking(-0.4).multilineTextAlignment(.center)
            Text(p.detail).font(.velvo(17)).foregroundStyle(Teinte.secondaire).multilineTextAlignment(.center).frame(maxWidth: 440)
            HStack(spacing: 12) {
                if !p.definitive { Button("Réessayer") { s.reessayer() }.buttonStyle(BoutonPlein()).frame(width: 170) }
                if s.enDirect { Button("Chaîne suivante") { modele.lecture.zapper(1) }.font(.velvo(18, .demi)).buttonStyle(.plain).padding(.horizontal, 24).frame(height: 54).background(.white.opacity(0.16), in: .capsule) }
            }
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background { Color.black.opacity(0.7).ignoresSafeArea() }
    }
}

// MARK: - Volets

/// Les chaînes de la catégorie, sans quitter l’image.
private struct VoletChaines: View {
    let fermer: () -> Void
    @Environment(Modele.self) private var modele

    var body: some View {
        let l = modele.lecture, ici = l.chaineEnCours?.id
        let toutes = modele.chaines(l.groupe)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(titre(l.groupe)).font(.velvo(22, .gras)).lineLimit(1)
                Text(Temps.nombre(toutes.count)).font(.velvo(16, .moyen)).foregroundStyle(Teinte.secondaire)
                Spacer()
                Button("Fermer", systemImage: "xmark", action: fermer).labelStyle(.iconOnly).font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
            }
            .padding(.leading, 18).padding(.trailing, 6).padding(.top, 8)
            ScrollViewReader { lecteur in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(toutes) { c in
                            let p = modele.guide.enCours(c)
                            Button { l.chaine(c, dans: l.groupe) } label: {
                                HStack(spacing: 12) {
                                    TuileLogo(adresse: c.logo, nom: c.nom, largeur: 76, hauteur: 48, rayon: 11)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(c.nom).font(.velvo(17, .demi)).lineLimit(1)
                                        if let p {
                                            Text(p.titre).font(.velvo(14)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                                            BarreAvancee(part: modele.maintenant.timeIntervalSince(p.debut) / max(1, p.duree)).frame(maxWidth: 170)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 10).frame(height: 68).background(c.id == ici ? .white.opacity(0.18) : .clear, in: .rect(cornerRadius: 16)).contentShape(.rect)
                            }
                            .buttonStyle(Appui()).id(c.id).task(id: c.id) { modele.guide.demander(c) }
                        }
                    }
                    .padding(.horizontal, 8).padding(.bottom, 14)
                }
                .onAppear { if let ici { lecteur.scrollTo(ici, anchor: .center) } }
                .onChange(of: ici) { if let ici { withAnimation(.snappy) { lecteur.scrollTo(ici, anchor: .center) } } }
            }
        }
    }

    private func titre(_ g: Groupe) -> String {
        switch g {
        case .favoris: "Mes chaînes"
        case .toutes: "Toutes les chaînes"
        case let .categorie(id): modele.etalage.categorie(id).map { $0.court.isEmpty ? $0.nom : $0.court } ?? "Chaînes"
        }
    }
}

/// Image, langue, sous-titres, vitesse, version et lecteur.
private struct VoletReglages: View {
    @Environment(Modele.self) private var modele

    var body: some View {
        let s = modele.lecture.seance
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if s.audio.count > 1 { groupe("Langue") { ForEach(s.audio) { p in ligne(p.nom, p.active) { s.choisirAudio(p.id) } } } }
                if !s.sousTitres.isEmpty {
                    groupe("Sous-titres") {
                        ligne("Sans", !s.sousTitres.contains(where: \.active)) { s.choisirSousTitre(nil) }
                        ForEach(s.sousTitres) { p in ligne(p.nom, p.active) { s.choisirSousTitre(p.id) } }
                    }
                }
                groupe("Image") {
                    ligne("Automatique", s.imageMax == nil, s.image.map(nomDefinition)) { s.choisirImage(nil) }
                    ForEach(s.images, id: \.height) { t in ligne(nomDefinition(t), s.imageMax == t) { s.choisirImage(t) } }
                }
                if !s.enDirect { groupe("Vitesse") { ForEach([0.5, 0.75, 1, 1.25, 1.5, 2], id: \.self) { v in ligne(v == 1 ? "Normale" : "\(v.formatted(.number.locale(Locale(identifier: "fr_FR"))))×", s.vitesse == v) { s.choisirVitesse(v) } } } }
                let versions = (s.media?.versions ?? []).distinctes
                if versions.count > 1 {
                    let actuelle = s.essai?.version?.signature
                    groupe("Version") {
                        ForEach(versions, id: \.signature) { v in
                            Button {
                                if let m = s.media { modele.prefs.versions[m.repere.map { $0.genre == .film ? $0.cle : "serie:\($0.id)" } ?? m.cle] = v.signature }
                                s.changerVersion(v)
                            } label: { LigneVersion(v: v, active: v.signature == actuelle, memeLangue: versions.memeLangue) }.buttonStyle(.plain)
                        }
                    }
                }
                if s.lecteurs.count > 1 {
                    groupe("Lecteur") {
                        ligne("iPhone", s.essai?.moteur == .apple, "conseillé") { s.choisirLecteur(.apple) }
                        ligne("VLC", s.essai?.moteur == .vlc, "si le son ou l’image manque") { s.choisirLecteur(.vlc) }
                    }
                }
            }
            .padding(20)
        }
    }

    private func groupe<C: View>(_ titre: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titre).font(.velvo(20, .gras)).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            c()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func ligne(_ nom: String, _ active: Bool, _ detail: String? = nil, _ faire: @escaping () -> Void) -> some View {
        Button(action: faire) {
            HStack(spacing: 8) {
                Text(nom).font(.velvo(17, active ? .demi : .normal))
                if let detail { Text(detail).font(.velvo(15)).foregroundStyle(Teinte.secondaire) }
                Spacer()
                if active { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)) }
            }
            .frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }
}
