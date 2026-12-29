import SwiftUI
import VelvoCoeur

/// Une ligne de l’Annuaire. Un même pays peut s’y trouver deux fois : en haut, et à sa place dans sa région.
nonisolated enum LigneAnnuaire: Identifiable, Equatable {
    case region(Region)
    case pays(PaysVu)
    case categorie(CategorieVue)
    case trouvees(Int)

    /// Le bloc du haut.
    static let maison = "maison"
    var id: String {
        switch self {
        case let .region(r): "r/\(r.id)"
        case let .pays(p): "p/\(p.bloc)/\(p.rayon.id)"
        case let .categorie(k): "c/\(k.bloc)/\(k.categorie.id)"
        case .trouvees: "trouvees"
        }
    }
    static func == (a: Self, b: Self) -> Bool {
        switch (a, b) {
        case let (.region(x), .region(y)): x.id == y.id && x.rayons.count == y.rayons.count
        case let (.pays(x), .pays(y)): x == y
        case let (.categorie(x), .categorie(y)): x == y
        case let (.trouvees(x), .trouvees(y)): x == y
        default: false
        }
    }
}
nonisolated struct PaysVu: Equatable {
    var genre: Genre, rayon: RayonVu
    /// « maison » pour celui du haut, sinon sa région.
    var bloc: String
    var ouvert: Bool
    var images: [String]
    /// Le seul pays de la liste : rien à replier.
    var seul = false
    var maison: Bool { bloc == LigneAnnuaire.maison }
}
nonisolated struct CategorieVue: Equatable {
    var categorie: Categorie
    var bloc: String
    var epinglee: Bool
    var images: [String]
    var derniere = false
    /// Dans les résultats, on rappelle le pays.
    var avecPays = false
}

private extension [Region] {
    /// Un préfixe dont la maison est le seul pays n’a rien d’autre à montrer.
    func sauf(_ maison: RayonVu?) -> [Region] { filter { $0.rayons.count > 1 || $0.rayons.first?.id != maison?.id } }
}

/// Le 7 : tout le catalogue dans une seule grande liste. Le pays de l’utilisateur est ouvert en haut, les autres se déplient sur place.
struct Annuaire: View {
    let genre: Genre
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation
    @State private var defilement = Defilement()
    @State private var ouverts: Set<String> = []
    @State private var maisonFermee = false
    @State private var saisie = ""
    @FocusState private var cherche: Bool

    var body: some View {
        let regions = modele.etalage.regions(genre), maison = modele.maisons[genre], autres = regions.sauf(maison)
        ZStack {
            if regions.isEmpty { vide } else {
                GrandeListe(
                    tranches: [Tranche(id: cherchee.isEmpty ? "tout" : "resultats", lignes: cherchee.isEmpty ? tout(autres, maison) : resultats(regions, maison))],
                    defilement: defilement, tete: (AnyView(tete), agrandi(130)),
                    hauteur: { l in
                        switch l {
                        case .region: agrandi(66)
                        case .pays: agrandi(78)
                        case let .categorie(k): agrandi(70) + (k.derniere ? 16 : 0)
                        case .trouvees: agrandi(44)
                        }
                    },
                    hauteurTitre: { $0.id == "tout" && !autres.isEmpty ? 58 : 0 },
                    repere: { l in
                        switch l {
                        case let .region(r): r.id
                        case let .pays(p): p.bloc
                        case let .categorie(k): k.bloc
                        case .trouvees: ""
                        }
                    },
                    cellule: { l in ligne(l).environment(modele).environment(navigation) },
                    titre: { _ in Prefixes(regions: autres, maison: maison, defilement: defilement) })
                    .ignoresSafeArea()
                    .overlay(alignment: .top) { CacheHeure() }
            }
        }
        .background(Teinte.fond)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationTitle(genre.nom)
        .sensoryFeedback(.selection, trigger: ouverts).sensoryFeedback(.selection, trigger: maisonFermee)
    }

    private var cherchee: String { saisie.trimmingCharacters(in: .whitespaces) }

    // MARK: Lignes

    private func tout(_ regions: [Region], _ maison: RayonVu?) -> [LigneAnnuaire] {
        var l: [LigneAnnuaire] = []
        // Un seul pays : ses catégories suffisent, sans rien à replier.
        if let maison { l += bloc(maison, LigneAnnuaire.maison, ouvert: regions.isEmpty || !maisonFermee, seul: regions.isEmpty) }
        for r in regions {
            if r.rayons.count > 1 { l.append(.region(r)) }
            for x in r.rayons { l += bloc(x, r.id, ouvert: ouverts.contains(x.id)) }
        }
        return l
    }

    private func bloc(_ r: RayonVu, _ bloc: String, ouvert: Bool, seul: Bool = false) -> [LigneAnnuaire] {
        let pays = LigneAnnuaire.pays(PaysVu(genre: genre, rayon: r, bloc: bloc, ouvert: ouvert, images: modele.etalage.images(genre, rayon: r.id), seul: seul))
        if !ouvert { return [pays] }
        let l = modele.rangees(r)
        return [pays] + l.enumerated().map { i, k in .categorie(vue(k, bloc, derniere: i == l.count - 1)) }
    }

    private func vue(_ k: Categorie, _ bloc: String, derniere: Bool = false, avecPays: Bool = false) -> CategorieVue {
        CategorieVue(categorie: k, bloc: bloc, epinglee: modele.prefs.epinglees.contains(k.id), images: modele.etalage.images(k.id), derniere: derniere, avecPays: avecPays)
    }

    /// Le pays de l’utilisateur d’abord, puis les autres dans l’ordre du fournisseur.
    private func resultats(_ regions: [Region], _ maison: RayonVu?) -> [LigneAnnuaire] {
        let siennes = maison.map(modele.rangees) ?? []
        let l = modele.chercheur.chercher(cherchee, dans: siennes + regions.rayons.filter { $0.id != maison?.id }.flatMap(\.categories))
        return [.trouvees(l.count)] + l.map { .categorie(vue($0, "resultats", avecPays: true)) }
    }

    @ViewBuilder private func ligne(_ l: LigneAnnuaire) -> some View {
        switch l {
        case let .region(r):
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(r.nom).font(.velvo(28, .gras))
                Text("\(r.rayons.count)").font(.velvo(20, .moyen)).foregroundStyle(Teinte.secondaire)
                Spacer()
            }
            .padding(.horizontal, marge).padding(.bottom, 8).frame(maxHeight: .infinity, alignment: .bottom)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        case let .pays(p): LignePays(p: p) { basculer(p) }
        case let .categorie(k): LigneCategorie(k: k, genre: genre)
        case let .trouvees(n):
            Text(n == 0 ? "Aucune catégorie à ce nom" : n == 1 ? "1 catégorie trouvée" : n == 200 ? "Plus de 200 catégories trouvées" : "\(n) catégories trouvées")
                .font(.velvo(16)).foregroundStyle(Teinte.secondaire).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, marge)
        }
    }

    private func basculer(_ p: PaysVu) {
        withAnimation(.snappy) {
            if p.maison { maisonFermee.toggle() } else if ouverts.remove(p.rayon.id) == nil { ouverts.insert(p.rayon.id) }
        }
    }

    // MARK: Haut de la page

    private var tete: some View {
        VStack(spacing: 14) {
            HStack {
                Text(genre.nom).font(.velvo(36, .gras)).tracking(-0.8).accessibilityAddTraits(.isHeader)
                Spacer()
                BoutonRond(icone: "heart", nom: genre == .direct ? "Mes chaînes" : "Ma liste") { navigation.aller(genre == .direct ? .favoris : .maListe) }
            }
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .medium)).foregroundStyle(Teinte.secondaire)
                TextField("Chercher un pays, une catégorie", text: $saisie, prompt: Text("Chercher un pays, une catégorie").foregroundStyle(Teinte.secondaire))
                    .font(.velvo(18, .moyen)).focused($cherche).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search)
                if !saisie.isEmpty {
                    Button("Effacer", systemImage: "xmark.circle.fill") { saisie = "" }.labelStyle(.iconOnly).foregroundStyle(Teinte.secondaire).frame(width: 40, height: 44)
                }
            }
            .padding(.leading, 16).padding(.trailing, saisie.isEmpty ? 16 : 4).frame(height: 50).background(Teinte.surface, in: .capsule)
            .contentShape(.capsule).onTapGesture { cherche = true }
        }
        .padding(.horizontal, marge).frame(maxHeight: .infinity, alignment: .center)
        .environment(modele).environment(navigation)
    }

    @ViewBuilder private var vide: some View {
        VStack(spacing: 0) {
            tete.frame(height: 130)
            Spacer()
            if modele.chargement {
                VStack(spacing: 16) {
                    ProgressView().controlSize(.large)
                    Text(genre == .direct ? "Tes chaînes arrivent" : genre == .films ? "Tes films arrivent" : "Tes séries arrivent").font(.velvo(17)).foregroundStyle(Teinte.secondaire)
                }
            } else if let e = modele.erreur {
                Rien(icone: "wifi.exclamationmark", titre: "Rien à montrer pour l’instant", detail: e, bouton: ("Réessayer", { modele.sources.forEach { modele.actualiser($0) } }))
            } else {
                Rien(icone: genre == .direct ? "tv" : "film", titre: genre == .direct ? "Aucune chaîne" : genre == .films ? "Aucun film" : "Aucune série", detail: "Ta source n’en propose pas.")
            }
            Spacer()
            Spacer()
        }
    }
}

/// Cache ce qui défile derrière l’heure et la batterie.
struct CacheHeure: View {
    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 0).background(Teinte.fond, ignoresSafeAreaEdges: .top)
            Spacer(minLength: 0)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Le repère des cartes, une goutte et son point : celui d’iOS ressemble à une manette à cette taille.
private struct Punaise: Shape {
    func path(in r: CGRect) -> Path {
        // Dessiné dans un cadre de 16 sur 20, la pointe en bas.
        let u = min(r.width / 16, r.height / 20), x0 = r.midX - 8 * u, y0 = r.midY - 10 * u
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x0 + x * u, y: y0 + y * u) }
        var d = Path()
        d.move(to: p(0, 8))
        d.addArc(center: p(8, 8), radius: 8 * u, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        d.addCurve(to: p(8, 20), control1: p(16, 13), control2: p(10.5, 18))
        d.addCurve(to: p(0, 8), control1: p(5.5, 18), control2: p(0, 13))
        d.closeSubpath()
        d.addEllipse(in: CGRect(origin: p(5.2, 5.2), size: CGSize(width: 5.6 * u, height: 5.6 * u)))
        return d
    }
}

/// Les préfixes du fournisseur, toujours sous la main : toucher l’un d’eux y descend d’un coup.
private struct Prefixes: View {
    let regions: [Region]
    let maison: RayonVu?
    let defilement: Defilement
    /// Les autres passent sous celle de la maison.
    @State private var dessous = false

    var body: some View {
        let actif = defilement.repere
        HStack(spacing: 0) {
            // Celle de la maison ne bouge jamais : on y revient toujours d’un geste.
            if let maison { pastille(maison.nom, chezSoi: true, LigneAnnuaire.maison, actif) { defilement.enHaut() }.padding(.leading, marge) }
            ScrollViewReader { lecteur in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(regions) { r in
                            pastille(r.nom, r.id, actif) { defilement.aller(ligne: r.rayons.count > 1 ? "r/\(r.id)" : "p/\(r.id)/\(r.rayons[0].id)") }
                        }
                    }
                    .padding(.leading, maison == nil ? marge : 8).padding(.trailing, marge)
                }
                .scrollIndicators(.hidden)
                .mask { HStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: maison != nil && dessous ? 28 : 0); Color.black } }
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.x > 4 } action: { _, oui in withAnimation(.easeOut(duration: 0.15)) { dessous = oui } }
                .onChange(of: actif) {
                    guard let actif else { return }
                    withAnimation(.snappy) { if actif == LigneAnnuaire.maison { if let r = regions.first { lecteur.scrollTo(r.id, anchor: .center) } } else { lecteur.scrollTo(actif, anchor: .center) } }
                }
            }
        }
        .frame(maxHeight: .infinity)
        .background(alignment: .top) { LinearGradient(stops: [.init(color: Teinte.fond, location: 0.86), .init(color: Teinte.fond.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom) }
    }

    private func pastille(_ nom: String, chezSoi: Bool = false, _ id: String, _ actif: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if chezSoi { Punaise().stroke(style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)).frame(width: 12, height: 15) }
                Text(nom).font(.velvo(17, .demi)).lineLimit(1)
            }
            .fixedSize().foregroundStyle(id == actif ? Teinte.encre : .white).padding(.horizontal, 16).frame(height: 40)
            .background(id == actif ? .white : Teinte.surface, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(Appui()).id(id).accessibilityAddTraits(id == actif ? .isSelected : [])
    }
}

/// Un pays : fermé, une ligne et trois images ; ouvert, l’en-tête de son bloc.
private struct LignePays: View {
    let p: PaysVu
    let basculer: () -> Void
    @Environment(Modele.self) private var modele
    @State private var perdues: Set<String> = []
    private var grand: Bool { p.maison || p.ouvert }

    var body: some View {
        Button(action: basculer) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        if p.maison, !p.rayon.rayon.nom.isEmpty, let x = p.rayon.rayon.prefixe { Text(x).font(.velvo(25, .gras)).foregroundStyle(.white.opacity(0.5)) }
                        Text(p.rayon.nom).font(.velvo(grand ? 25 : 20, grand ? .gras : .demi)).contentTransition(.interpolate).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    Text(p.rayon.categories.count > 1 ? "\(p.rayon.categories.count) catégories" : p.genre.compter(p.rayon.rayon.nombre)).font(.velvo(15)).foregroundStyle(Teinte.secondaire)
                }
                Spacer(minLength: 6)
                if !p.ouvert { images.transition(.opacity) }
                if !p.seul { Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(Teinte.secondaire).rotationEffect(.degrees(p.ouvert ? 180 : 0)).frame(width: 18) }
            }
            .padding(.horizontal, p.ouvert ? 28 : marge).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect)
        }
        .buttonStyle(.plain).allowsHitTesting(!p.seul)
        .background { UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous).fill(Teinte.bloc).padding(.horizontal, 12).padding(.top, 4).opacity(p.ouvert ? 1 : 0) }
        .animation(.snappy(duration: 0.28), value: p.ouvert)
        .contextMenu { if !p.maison { Button("Toujours ouvrir en premier", systemImage: "mappin.and.ellipse") { modele.habiter(p.genre, p.rayon) } } }
        .accessibilityHint(p.ouvert ? "Replie ses catégories" : "Déplie ses catégories")
    }

    @ViewBuilder private var images: some View {
        if p.genre == .direct {
            HStack(spacing: 5) {
                ForEach(p.images.filter { !perdues.contains($0) && !Images.partage.absente($0) }.prefix(3), id: \.self) { u in TuileLogo(adresse: u, nom: "", largeur: 54, hauteur: 42, rayon: 11) { perdues.insert(u) } }
            }
        } else { ImageCategorie(genre: p.genre, images: p.images, nom: "", largeur: 100, hauteur: 48, rayon: 12) }
    }
}

/// Une catégorie, avec de quoi la reconnaître d’un coup d’œil.
struct LigneCategorie: View {
    let k: CategorieVue
    let genre: Genre
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    var body: some View {
        HStack(spacing: 0) {
            Button { navigation.aller(.categorie(genre, k.categorie.id)) } label: {
                HStack(spacing: 14) {
                    ImageCategorie(genre: genre, images: k.images, nom: k.categorie.court, largeur: genre == .direct ? 88 : 112, hauteur: 54)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(k.categorie.court.isEmpty ? k.categorie.nom : k.categorie.court).font(.velvo(18, .demi)).lineLimit(1).minimumScaleFactor(0.8)
                        Text(detail).font(.velvo(15)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(Appui())
            Button { withAnimation(.snappy) { modele.prefs.epingler(k.categorie.id) } } label: {
                Image(systemName: k.epinglee ? "pin.fill" : "pin").font(.system(size: 17, weight: .medium)).foregroundStyle(k.epinglee ? .white : .white.opacity(0.42)).frame(width: 44).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel(k.epinglee ? "Ne plus épingler" : "Épingler en haut").sensoryFeedback(.impact(weight: .light), trigger: k.epinglee)
        }
        .padding(.leading, 26).padding(.trailing, 16).padding(.bottom, k.derniere ? 16 : 0)
        .background { if !k.avecPays { UnevenRoundedRectangle(bottomLeadingRadius: k.derniere ? 26 : 0, bottomTrailingRadius: k.derniere ? 26 : 0, style: .continuous).fill(Teinte.bloc).padding(.horizontal, 12).padding(.bottom, k.derniere ? 8 : 0) } }
        .contextMenu {
            Button(k.epinglee ? "Ne plus épingler" : "Épingler en haut", systemImage: k.epinglee ? "pin.slash" : "pin") { modele.prefs.epingler(k.categorie.id) }
            Button("Masquer", systemImage: "eye.slash") {
                withAnimation(.snappy) { modele.prefs.masquer(k.categorie.id) }
                modele.refaire()
            }
        }
    }

    private var detail: String {
        let n = genre.compter(k.categorie.nombre)
        guard k.avecPays else { return n }
        let ou = [k.categorie.prefixe, k.categorie.nomRayon.isEmpty ? nil : k.categorie.nomRayon].compactMap { $0 }.joined(separator: " ")
        return ou.isEmpty ? n : "\(ou), \(n)"
    }
}
