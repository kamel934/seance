import SwiftUI
import VelvoCoeur

nonisolated enum LigneContenu: Identifiable, Equatable {
    case chaine(Chaine, rang: Int, dans: String)
    case oeuvre(Oeuvre, Genre, dans: String)
    case tout(Categorie)

    var id: String {
        switch self {
        case let .chaine(c, _, k): "\(k)/\(c.id)"
        case let .oeuvre(o, _, k): "\(k)/\(o.id)"
        case let .tout(k): "\(k.id)//tout"
        }
    }
    var categorie: String { switch self { case let .chaine(_, _, k), let .oeuvre(_, _, k): k; case let .tout(k): k.id } }
}

/// La liste du 8 : les catégories d’un pays se suivent, chacune sous son titre. Le pouce sur le bord droit saute de l’une à l’autre.
struct EnContinu: View {
    let genre: Genre
    /// La catégorie que l’on vient de toucher.
    let depart: String
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation
    @State private var defilement = Defilement()
    @State private var pays: RayonVu?
    @State private var tranches: [Tranche<LigneContenu>] = []
    /// Titres et nombres des tranches.
    @State private var categories: [Categorie] = []

    var body: some View {
        let regle = categories.count > 1
        GrandeListe(
            tranches: tranches, defilement: defilement, depart: depart, indicateur: !regle,
            hauteur: { l in switch l { case .chaine: agrandi(80); case .oeuvre: 122; case .tout: agrandi(64) } },
            hauteurTitre: { _ in agrandi(50) },
            titreLu: { t in categories.first { $0.id == t.id }.map { "\($0.court.isEmpty ? $0.nom : $0.court), \(genre.compter($0.nombre))" } ?? "" },
            repere: \.categorie,
            cellule: { l in
                Group {
                    switch l {
                    case let .chaine(c, rang, k): LigneChaine(c: c, rang: rang) { modele.lecture.chaine(c, dans: .categorie(k)) }
                    case let .oeuvre(o, g, _): LigneOeuvre(o: o, genre: g)
                    case let .tout(k): VoirTout(k: k)
                    }
                }
                .padding(.trailing, regle ? 40 : 8).environment(modele).environment(navigation)
            },
            titre: { t in TitreCategorie(k: categories.first { $0.id == t.id }) })
            .ignoresSafeArea()
            .overlay { if regle { Regle(categories: categories, defilement: defilement) } }
            .background(Teinte.fond)
            .navigationTitle(titre).navigationBarTitleDisplayMode(.inline)
            .toolbar { barre }
            .toolbarBackground(Teinte.fond, for: .navigationBar).toolbarBackgroundVisibility(.visible, for: .navigationBar)
            .onAppear { if pays == nil { choisir(modele.etalage.regions(genre).rayons.first { r in r.categories.contains { $0.id == depart } }) } }
            .onChange(of: modele.prefs.epinglees) { remplir() }
            .onChange(of: modele.etalage.catalogue.date) { choisir(pays.flatMap { modele.etalage.rayon(genre, $0.id) } ?? pays) }
    }

    private var titre: String { pays.map(\.nom) ?? genre.nom }

    @ToolbarContentBuilder private var barre: some ToolbarContent {
        let regions = modele.etalage.regions(genre)
        ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        ToolbarItem(placement: .topBarLeading) {
            if regions.rayons.count > 1 {
                Menu {
                    ForEach(regions) { r in
                        if r.rayons.count == 1 { choix(r.rayons[0], r.nom) } else { Menu(r.nom) { ForEach(r.rayons) { choix($0, $0.nom) } } }
                    }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        if let p = pays?.rayon, !p.nom.isEmpty, let x = p.prefixe { Text(x).font(.velvo(26, .gras)).foregroundStyle(.white.opacity(0.5)) }
                        Text(titre).font(.velvo(26, .gras)).lineLimit(1).minimumScaleFactor(0.7)
                        Image(systemName: "chevron.down").font(.system(size: 14, weight: .bold)).foregroundStyle(Teinte.secondaire)
                    }
                    .foregroundStyle(.white).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 270, alignment: .leading)
                }
                .menuOrder(.fixed).accessibilityLabel("\(titre), changer de pays")
            } else { Text(genre.nom).font(.velvo(26, .gras)).lineLimit(1).fixedSize() }
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .topBarTrailing) {
            Button(genre == .direct ? "Mes chaînes" : "Ma liste", systemImage: "heart") { navigation.aller(genre == .direct ? .favoris : .maListe) }
        }
    }

    private func choix(_ r: RayonVu, _ nom: String) -> some View {
        Button { choisir(r) } label: { if r.id == pays?.id { Label(nom, systemImage: "checkmark") } else { Text(nom) } }
    }

    private func choisir(_ r: RayonVu?) {
        let autre = pays != nil && pays?.id != r?.id
        pays = r
        remplir()
        if autre { defilement.enHaut() }
    }

    private func remplir() {
        guard let pays else { return }
        let e = modele.etalage
        categories = modele.rangees(pays)
        tranches = categories.map { k in
            if genre == .direct { return Tranche(id: k.id, lignes: e.chaines(categorie: k.id).enumerated().map { .chaine($1, rang: $0 + 1, dans: k.id) }) }
            let l = e.oeuvres(categorie: k.id, limite: 60)
            return Tranche(id: k.id, lignes: l.map { .oeuvre($0, genre, dans: k.id) } + (k.nombre > l.count ? [.tout(k)] : []))
        }
    }
}

private struct TitreCategorie: View {
    let k: Categorie?
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(k.map { $0.court.isEmpty ? $0.nom : $0.court } ?? "").font(.velvo(21, .gras)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            if let k { Text(Temps.nombre(k.nombre)).font(.velvo(16, .moyen)).foregroundStyle(Teinte.secondaire) }
            Spacer(minLength: 0)
        }
        .padding(.leading, marge).padding(.trailing, 44).frame(maxHeight: .infinity).background(Teinte.fond)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Lignes

/// Une chaîne : son numéro, son logo, ce qui passe et jusqu’à quand.
struct LigneChaine: View {
    let c: Chaine
    var rang: Int?
    let lancer: () -> Void
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    var body: some View {
        let p = modele.guide.enCours(c), favorite = modele.prefs.chainesFavorites.contains(c.id)
        HStack(spacing: 0) {
            Button(action: lancer) {
                HStack(spacing: 12) {
                    if let rang { Text("\(rang)").font(.velvo(14, .moyen)).monospacedDigit().foregroundStyle(Teinte.secondaire).lineLimit(1).minimumScaleFactor(0.6).frame(width: 26) }
                    TuileLogo(adresse: c.logo, nom: c.nom)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 7) {
                            Text(c.nom).font(.velvo(17, .demi)).lineLimit(1)
                            if c.versions.contains(where: { $0.qualite == .uhd }) { Etiquette(texte: "4K") }
                        }
                        if let p {
                            Text(p.titre).font(.velvo(15)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                            HStack(spacing: 8) {
                                BarreAvancee(part: modele.maintenant.timeIntervalSince(p.debut) / max(1, p.duree))
                                Text(Temps.heure(p.fin)).font(.velvo(14)).foregroundStyle(Teinte.secondaire).fixedSize()
                            }
                            .frame(maxWidth: 210)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, rang == nil ? marge : 12).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(Appui())
            Button { withAnimation(.snappy) { modele.prefs.basculerFavorite(c.id) } } label: {
                Image(systemName: favorite ? "heart.fill" : "heart").font(.system(size: 19, weight: .medium)).foregroundStyle(favorite ? Teinte.rouge : .white.opacity(0.42)).contentTransition(.symbolEffect(.replace))
                    .frame(width: 44).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel(favorite ? "Retirer de mes chaînes" : "Ajouter à mes chaînes").sensoryFeedback(.impact(weight: .light), trigger: favorite)
        }
        .contextMenu {
            Button("Regarder", systemImage: "play") { lancer() }
            Button("Programme", systemImage: "list.bullet") { navigation.aller(.chaine(c.id)) }
            Button(favorite ? "Retirer de mes chaînes" : "Ajouter à mes chaînes", systemImage: favorite ? "heart.slash" : "heart") { modele.prefs.basculerFavorite(c.id) }
        }
        .task(id: c.id) {
            // Un défilement rapide ne demande rien au serveur.
            try? await Task.sleep(for: .milliseconds(180))
            if !Task.isCancelled { modele.guide.demander(c) }
        }
    }
}

/// Un film ou une série : son affiche, son année, sa note.
struct LigneOeuvre: View {
    let o: Oeuvre, genre: Genre
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    var body: some View {
        let cle = Une.cle(genre, o.id), gardee = modele.prefs.maListe.contains(cle)
        HStack(spacing: 0) {
            Button { navigation.aller(.oeuvre(genre, o.id)) } label: {
                HStack(spacing: 14) {
                    Affiche(adresse: o.affiche, titre: o.titre, largeur: 72, rayon: 11, taille: .vignette)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(o.titre).font(.velvo(18, .demi)).lineLimit(2).multilineTextAlignment(.leading)
                        HStack(spacing: 10) {
                            if let a = o.annee { Text(String(a)) }
                            if let n = o.note, n > 0 { Note(n: n) }
                        }
                        .font(.velvo(15)).foregroundStyle(Teinte.secondaire)
                        HStack(spacing: 6) { ForEach(o.versions.etiquettes, id: \.self) { Etiquette(texte: $0) } }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, marge).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(Appui())
            Button { withAnimation(.snappy) { modele.prefs.basculerListe(cle) } } label: {
                Image(systemName: gardee ? "heart.fill" : "heart").font(.system(size: 19, weight: .medium)).foregroundStyle(gardee ? Teinte.rouge : .white.opacity(0.42)).contentTransition(.symbolEffect(.replace))
                    .frame(width: 44).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel(gardee ? "Retirer de Ma liste" : "Ajouter à Ma liste").sensoryFeedback(.impact(weight: .light), trigger: gardee)
        }
    }
}

struct Note: View {
    let n: Double
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill").font(.system(size: 11)).foregroundStyle(Teinte.etoile)
            Text(String(format: "%.1f", n).replacingOccurrences(of: ".", with: ",")).foregroundStyle(Teinte.etoile)
        }
        .fixedSize().accessibilityElement(children: .ignore).accessibilityLabel("Note \(String(format: "%.1f", n)) sur 10")
    }
}

private struct VoirTout: View {
    let k: Categorie
    @Environment(Navigation.self) private var navigation
    var body: some View {
        Button { navigation.aller(.tout(k.genre, k.id)) } label: {
            HStack {
                Text("Voir les \(k.genre.compter(k.nombre))").font(.velvo(17, .demi))
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Teinte.secondaire)
            }
            .padding(.horizontal, 18).frame(maxHeight: .infinity).background(Teinte.surface, in: .rect(cornerRadius: 16)).padding(.leading, marge).padding(.trailing, 8).padding(.vertical, 6)
        }
        .buttonStyle(Appui())
    }
}

// MARK: - Règle et loupe

/// Un trait par catégorie au bord de l’écran. Sous le pouce, les noms grossissent et la liste saute à celui que l’on vise.
private struct Regle: View {
    let categories: [Categorie]
    let defilement: Defilement
    @State private var doigt: CGFloat?
    @State private var vise = 0

    var body: some View {
        GeometryReader { g in
            let n = CGFloat(categories.count)
            let pas = min(28, (g.size.height - 90) / n)
            let haut = (g.size.height - pas * n) / 2
            ZStack(alignment: .topTrailing) {
                if let doigt { Loupe(categories: categories, doigt: doigt, haut: haut, pas: pas, vise: vise).transition(.opacity) }
                traits(pas, haut).opacity(doigt == nil ? 1 : 0)
                Color.clear.frame(width: 44, height: pas * n + 60).contentShape(.rect).offset(y: haut - 30)
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { d in
                            let y = d.location.y + haut - 30
                            if doigt == nil { withAnimation(.easeOut(duration: 0.15)) { doigt = y } } else { doigt = y }
                            viser(Int(min(max((y - haut) / pas, 0), n - 1)))
                        }
                        .onEnded { _ in withAnimation(.easeOut(duration: 0.2)) { doigt = nil } })
                    .accessibilityElement().accessibilityLabel("Catégories").accessibilityValue(nom(actuelle)).accessibilityIdentifier("regle")
                    .accessibilityAdjustableAction { sens in viser(min(max(actuelle + (sens == .increment ? 1 : -1), 0), categories.count - 1)) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .sensoryFeedback(.selection, trigger: vise)
    }

    private var actuelle: Int { categories.firstIndex { $0.id == defilement.repere } ?? 0 }
    private func nom(_ i: Int) -> String { categories.indices.contains(i) ? categories[i].court : "" }

    private func viser(_ i: Int) {
        guard categories.indices.contains(i), i != vise || defilement.repere != categories[i].id else { return }
        vise = i
        defilement.aller(tranche: categories[i].id)
    }

    private func traits(_ pas: CGFloat, _ haut: CGFloat) -> some View {
        let ici = actuelle
        return VStack(alignment: .trailing, spacing: 0) {
            ForEach(categories.indices, id: \.self) { i in
                Capsule().fill(.white.opacity(i == ici ? 1 : 0.34)).frame(width: i == ici ? 20 : 11, height: min(3, pas * 0.6)).frame(height: pas)
            }
        }
        .padding(.trailing, 9).offset(y: haut).animation(.snappy(duration: 0.2), value: ici).allowsHitTesting(false)
    }
}

/// Les noms des catégories, plus grands près du pouce. Celui que l’on vise reste toujours à sa hauteur.
private struct Loupe: View {
    let categories: [Categorie]
    let doigt: CGFloat, haut: CGFloat, pas: CGFloat, vise: Int

    var body: some View {
        let n = categories.count
        let t = min(max((doigt - haut) / pas, 0), CGFloat(n) - 0.001)
        let poids = (0..<n).map { j in exp(-pow((CGFloat(j) + 0.5 - t) / 1.5, 2)) }
        let hauteurs = poids.map { pas + 30 * $0 }
        let ici = Int(t)
        let avant = hauteurs[..<ici].reduce(0, +) + (t - CGFloat(ici)) * hauteurs[ici]
        ZStack(alignment: .topTrailing) {
            Rectangle().fill(.ultraThinMaterial).mask { degrade }.overlay { Color.black.opacity(0.72).mask { degrade } }.ignoresSafeArea()
            VStack(alignment: .trailing, spacing: 0) {
                ForEach(0..<n, id: \.self) { j in
                    let taille = max(1, min(17, pas - 1.5) + 19 * poids[j])
                    Group {
                        if j == vise {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(Temps.nombre(categories[j].nombre)).font(.velvo(18, .moyen)).foregroundStyle(Teinte.secondaire)
                                Text(categories[j].court).font(.custom("InstrumentSans-SemiBold", fixedSize: (taille * 2).rounded() / 2))
                            }
                            .fixedSize()
                        } else {
                            // Une seule taille de texte, agrandie ensuite : rien à recomposer pendant le geste.
                            Text(categories[j].court).font(.custom("InstrumentSans-SemiBold", fixedSize: 36)).fixedSize().scaleEffect(taille / 36, anchor: .trailing).frame(width: 0, alignment: .trailing)
                        }
                    }
                    .opacity(taille < 6 ? 0 : 0.5 + 0.5 * poids[j]).frame(height: hauteurs[j])
                }
            }
            .padding(.trailing, 52).offset(y: doigt - avant)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var degrade: LinearGradient { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.55), .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing) }
}
