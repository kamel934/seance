import SwiftUI
import VelvoCoeur

/// Ce qui remplit une catégorie : une chaîne ou un titre par ligne, ou plusieurs côte à côte.
nonisolated enum LigneContenu: Identifiable, Equatable {
    case chaine(Chaine, rang: Int, dans: String)
    case chaines([Chaine], dans: String)
    case oeuvre(Oeuvre, Genre, dans: String)
    case oeuvres([Oeuvre], Genre, dans: String)
    case tout(Categorie)

    var id: String {
        switch self {
        case let .chaine(c, _, k): "\(k)/\(c.id)"
        case let .chaines(l, k): "\(k)/m/\(l[0].id)"
        case let .oeuvre(o, _, k): "\(k)/\(o.id)"
        case let .oeuvres(l, _, k): "\(k)/m/\(l[0].id)"
        case let .tout(k): "\(k.id)//tout"
        }
    }
    var categorie: String { switch self { case let .chaine(_, _, k), let .chaines(_, k), let .oeuvre(_, _, k), let .oeuvres(_, _, k): k; case let .tout(k): k.id } }

    /// Tout ce que contient une catégorie, ou ses `limite` premiers titres et de quoi voir les autres.
    static func de(_ k: Categorie, _ e: Etalage, en p: Presentation, limite: Int = .max) -> [LigneContenu] {
        if k.genre == .direct {
            let l = e.chaines(categorie: k.id)
            return p == .mosaique ? l.paquets(4).map { .chaines($0, dans: k.id) } : l.enumerated().map { .chaine($1, rang: $0 + 1, dans: k.id) }
        }
        let l = e.oeuvres(categorie: k.id, limite: limite)
        let lignes: [LigneContenu] = p == .liste ? l.map { .oeuvre($0, k.genre, dans: k.id) } : l.paquets(p == .colonnes ? 3 : 4).map { .oeuvres($0, k.genre, dans: k.id) }
        return lignes + (l.count == limite && k.nombre > limite ? [.tout(k)] : [])
    }
}

/// La hauteur de chaque ligne, connue d’avance. `cote` : la largeur d’une case.
struct HauteursContenu {
    let chaine: CGFloat, chaines: CGFloat, oeuvre: CGFloat, oeuvres: CGFloat, tout: CGFloat

    init(cote: CGFloat) {
        (chaine, oeuvre, tout) = (agrandi(52), max(74, agrandi(62)), agrandi(52))
        (chaines, oeuvres) = (CaseChaine.hauteur(cote) + 10, cote * 1.5 + 8)
    }

    func de(_ l: LigneContenu) -> CGFloat {
        switch l {
        case .chaine: chaine
        case .chaines: chaines
        case .oeuvre: oeuvre
        case .oeuvres: oeuvres
        case .tout: tout
        }
    }
}

/// Une ligne de contenu, telle qu’on la voit.
struct VueContenu: View {
    let ligne: LigneContenu
    let cote: CGFloat
    /// Dans la colonne de droite, la place est comptée.
    var serre = false
    @Environment(Modele.self) private var modele

    var body: some View {
        switch ligne {
        case let .chaine(c, rang, k): LigneChaine(c: c, rang: serre ? nil : rang, serre: serre) { modele.lecture.chaine(c, dans: .categorie(k)) }
        case let .chaines(l, k): rangee { ForEach(l) { c in CaseChaine(c: c, largeur: cote) { modele.lecture.chaine(c, dans: .categorie(k)) } } }
        case let .oeuvre(o, g, _): LigneOeuvre(o: o, genre: g)
        case let .oeuvres(l, g, _): rangee { ForEach(l) { CarteAffiche(u: Une(genre: g, oeuvre: $0), largeur: cote) } }
        case let .tout(k): VoirTout(k: k)
        }
    }

    private func rangee<C: View>(@ViewBuilder _ cases: () -> C) -> some View {
        HStack(alignment: .top, spacing: 8) {
            cases()
            Spacer(minLength: 0)
        }
        .padding(.leading, serre ? 10 : marge).padding(.top, serre ? 8 : 0).frame(maxHeight: .infinity, alignment: .top)
    }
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
    /// Pour la règle.
    @State private var categories: [Categorie] = []
    @Environment(\.placeEnBas) private var place
    /// Où reprendre quand la présentation change.
    @State private var reprise: String?

    var body: some View {
        let regle = categories.count > 1, p = modele.prefs.presentation(genre)
        Mesuree { largeur in
            let droite: CGFloat = regle ? 40 : 8, cote = maille(largeur - marge - max(droite, 14), 4, 8), mesures = HauteursContenu(cote: cote), hautTitre = agrandi(36)
            GrandeListe(
                tranches: tranches, defilement: defilement, depart: .tranche(reprise ?? depart), largeur: largeur, indicateur: !regle,
                hauteur: { mesures.de($0) },
                hauteurTitre: { _ in hautTitre },
                titreLu: { t in "\(t.nom), \(genre.compter(t.nombre))" },
                repere: { $0.categorie },
                cellule: { l in VueContenu(ligne: l, cote: cote).padding(.trailing, droite).environment(modele).environment(navigation) },
                titre: { t in TitreCategorie(nom: t.nom, nombre: t.nombre) })
                // Une autre présentation est une autre liste, ouverte au même endroit.
                .id(p)
        }
        .ignoresSafeArea()
        .overlay { if regle { Regle(categories: categories, defilement: defilement).padding(.bottom, place) } }
        .background(Teinte.fond)
        .navigationTitle(pays?.nom ?? genre.nom).navigationBarTitleDisplayMode(.inline)
        .toolbar { barre }
        .toolbarBackground(Teinte.fond, for: .navigationBar).toolbarBackgroundVisibility(.visible, for: .navigationBar)
        .onAppear { if pays == nil { choisir(modele.etalage.regions(genre).rayons.first { r in r.categories.contains { $0.id == depart } }) } }
        .onChange(of: modele.prefs.epinglees) { remplir() }
        .onChange(of: p) { remplir() }
        .onChange(of: modele.edition) { choisir(pays.flatMap { modele.etalage.rayon(genre, $0.id) } ?? pays) }
    }

    @ToolbarContentBuilder private var barre: some ToolbarContent {
        ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        ToolbarItem(placement: .topBarLeading) { MenuPays(genre: genre, pays: pays) { choisir($0) }.environment(modele) }.sharedBackgroundVisibility(.hidden)
        ToolbarItemGroup(placement: .topBarTrailing) {
            MenuAffichage(genre: genre, dansLaBarre: true) {
                reprise = defilement.repere
                return reprise
            }
            .environment(modele).environment(navigation)
            Button(genre == .direct ? "Mes chaînes" : "Ma liste", systemImage: "heart") { navigation.aller(genre == .direct ? .favoris : .maListe) }
        }
    }

    private func choisir(_ r: RayonVu?) {
        let autre = pays != nil && pays?.id != r?.id
        pays = r
        remplir()
        if autre { defilement.enHaut() }
    }

    private func remplir() {
        guard let pays else { return }
        let e = modele.etalage, p = modele.prefs.presentation(genre)
        categories = modele.rangees(pays)
        tranches = categories.map { Tranche(id: $0.id, nom: $0.titre, nombre: $0.nombre, lignes: LigneContenu.de($0, e, en: p, limite: 60)) }
    }
}

private struct TitreCategorie: View {
    let nom: String, nombre: Int
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(nom).font(.velvo(18, .gras)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            Text(Temps.nombre(nombre)).font(.velvo(14, .moyen)).foregroundStyle(Teinte.secondaire)
            Spacer(minLength: 0)
        }
        .padding(.leading, marge).padding(.trailing, 44).frame(maxHeight: .infinity).background(Teinte.fond)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Lignes

/// Ce que l’on peut faire d’une chaîne en restant appuyé dessus.
struct MenuChaine: View {
    let c: Chaine
    let lancer: () -> Void
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    var body: some View {
        let favorite = modele.prefs.chainesFavorites.contains(c.id)
        Button("Regarder", systemImage: "play") { lancer() }
        Button("Programme", systemImage: "list.bullet") { navigation.aller(.chaine(c.id)) }
        Button(favorite ? "Retirer de mes chaînes" : "Ajouter à mes chaînes", systemImage: favorite ? "heart.slash" : "heart") { modele.prefs.basculerFavorite(c.id) }
    }
}

/// Le nom d’une chaîne, ce qui y passe et jusqu’à quand.
struct TexteChaine: View {
    let c: Chaine
    var serre = false
    @Environment(Modele.self) private var modele

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(c.nom).font(.velvo(serre ? 15 : 16, .demi)).lineLimit(1)
                if c.en4K { Etiquette(texte: "4K") }
            }
            if let p = modele.guide.enCours(c) {
                HStack(spacing: 8) {
                    Text(p.titre).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(Temps.heure(p.fin)).monospacedDigit().fixedSize()
                }
                .font(.velvo(serre ? 13 : 14)).foregroundStyle(Teinte.secondaire)
                BarreAvancee(part: modele.maintenant.timeIntervalSince(p.debut) / max(1, p.duree), epaisseur: 2)
            }
        }
        .task(id: c.id) {
            // Un défilement rapide ne demande rien au serveur.
            try? await Task.sleep(for: .milliseconds(180))
            if !Task.isCancelled { modele.guide.demander(c) }
        }
    }
}

/// Une chaîne : son numéro, son logo, ce qui passe et jusqu’à quand.
struct LigneChaine: View {
    let c: Chaine
    var rang: Int?
    /// Dans la colonne de droite, la place est comptée.
    var serre = false
    let lancer: () -> Void
    @Environment(Modele.self) private var modele

    var body: some View {
        let favorite = modele.prefs.chainesFavorites.contains(c.id)
        HStack(spacing: 0) {
            Button(action: lancer) {
                HStack(spacing: 10) {
                    if let rang { Text("\(rang)").font(.velvo(13, .moyen)).monospacedDigit().foregroundStyle(Teinte.secondaire).lineLimit(1).minimumScaleFactor(0.6).frame(width: 24) }
                    TuileLogo(adresse: c.logo, nom: c.nom, largeur: serre ? 48 : 58, hauteur: serre ? 31 : 37, rayon: 8)
                    TexteChaine(c: c, serre: serre)
                    Spacer(minLength: 0)
                }
                .padding(.leading, rang != nil || serre ? 10 : marge).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(Appui())
            Marque(symbole: "heart", la: favorite, nom: favorite ? "Retirer de mes chaînes" : "Ajouter à mes chaînes", taille: serre ? 15 : 17) { modele.prefs.basculerFavorite(c.id) }
        }
        .contextMenu { MenuChaine(c: c, lancer: lancer) }
    }
}

/// Une chaîne en mosaïque : son logo, et son nom dessous.
struct CaseChaine: View {
    let c: Chaine
    let largeur: CGFloat
    let lancer: () -> Void
    @Environment(Modele.self) private var modele

    private static func logo(_ largeur: CGFloat) -> CGFloat { (largeur * 0.6).rounded() }
    static func hauteur(_ largeur: CGFloat) -> CGFloat { logo(largeur) + 4 + agrandi(17) }

    var body: some View {
        let favorite = modele.prefs.chainesFavorites.contains(c.id)
        Button(action: lancer) {
            VStack(spacing: 4) {
                TuileLogo(adresse: c.logo, nom: c.nom, largeur: largeur, hauteur: Self.logo(largeur), rayon: 10)
                    .overlay(alignment: .topTrailing) {
                        if favorite { Image(systemName: "heart.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(Teinte.rouge).frame(width: 20, height: 20).background(.black.opacity(0.5), in: .circle).padding(3) }
                    }
                // Coupé au milieu : « beIN SPORTS 1 » et « beIN SPORTS 2 » ne diffèrent que par la fin.
                nom.font(.velvo(13, .moyen)).lineLimit(1).truncationMode(.middle).frame(width: largeur)
            }
        }
        .buttonStyle(Appui())
        .accessibilityLabel([c.nom, c.en4K ? "4K" : nil, favorite ? "dans mes chaînes" : nil].compactMap { $0 }.joined(separator: ", "))
        .contextMenu { MenuChaine(c: c, lancer: lancer) }
    }

    private var nom: Text { c.en4K ? Text("\(c.nom) \(Text(verbatim: "4K").foregroundStyle(Teinte.secondaire))") : Text(c.nom) }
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
                HStack(spacing: 12) {
                    Affiche(adresse: o.affiche, titre: o.titre, largeur: 44, rayon: 7, taille: .vignette)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(o.titre).font(.velvo(16, .demi)).lineLimit(2).multilineTextAlignment(.leading)
                        HStack(spacing: 9) {
                            if let a = o.annee { Text(String(a)) }
                            if let n = o.note, n > 0 { Note(n: n) }
                            HStack(spacing: 5) { ForEach(o.versions.etiquettes, id: \.self) { Etiquette(texte: $0) } }
                        }
                        .font(.velvo(14)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, marge).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(Appui())
            Marque(symbole: "heart", la: gardee, nom: gardee ? "Retirer de Ma liste" : "Ajouter à Ma liste", taille: 17) { modele.prefs.basculerListe(cle) }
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
                Text("Voir les \(k.genre.compter(k.nombre))").font(.velvo(15, .demi))
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Teinte.secondaire)
            }
            .padding(.horizontal, 14).frame(maxHeight: .infinity).background(Teinte.surface, in: .rect(cornerRadius: 12)).padding(.leading, marge).padding(.trailing, 8).padding(.vertical, 5)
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
