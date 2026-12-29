import SwiftUI
import VelvoCoeur

private nonisolated struct CategorieColonne: Identifiable, Equatable {
    var k: Categorie
    var choisie: Bool, epinglee: Bool
    var id: String { k.id }
}

/// Les catégories d’un pays à gauche, ce que contient celle que l’on a choisie à droite : on passe de l’une à l’autre sans changer de page.
struct Colonnes: View {
    let genre: Genre
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation
    @State private var gauche = Defilement()
    @State private var droite = Defilement()
    @State private var pays: RayonVu?
    @State private var categories: [Categorie] = []
    @State private var choisie: Categorie?
    @State private var lignes: [LigneContenu] = []

    var body: some View {
        Group {
            if let pays, let choisie {
                Mesuree { l in
                    let colonne = (l * 0.3).rounded()
                    HStack(spacing: 0) {
                        liste(pays, choisie).id(pays.id).frame(width: colonne).background(.white.opacity(0.045))
                        contenu(choisie, l, cote: maille(l - colonne - 22, 3, 8))
                    }
                }
                .ignoresSafeArea()
            } else { RienEncore(genre: genre) }
        }
        .background(Teinte.fond)
        .navigationTitle(genre.nom).navigationBarTitleDisplayMode(.inline)
        .toolbar { barre }
        .toolbarBackground(Teinte.fond, for: .navigationBar).toolbarBackgroundVisibility(.visible, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: choisie?.id)
        .onAppear { if pays == nil { suivre() } }
        // La catégorie se choisit ici, ou depuis l’accueil et la recherche.
        .onChange(of: navigation.choisies[genre]) { suivre() }
        .onChange(of: modele.edition) { suivre() }
        .onChange(of: modele.prefs.epinglees) { if let pays { categories = modele.rangees(pays) } }
        .onChange(of: modele.maisons[genre]?.id) { if let m = modele.maisons[genre] { aller(m) } }
    }

    private func liste(_ pays: RayonVu, _ choisie: Categorie) -> some View {
        let epinglees = Set(modele.prefs.epinglees), hauteur = agrandi(44)
        return GrandeListe(
            tranches: [Tranche(id: pays.id, lignes: categories.map { CategorieColonne(k: $0, choisie: $0.id == choisie.id, epinglee: epinglees.contains($0.id)) })],
            defilement: gauche, depart: .voir(choisie.id), indicateur: false,
            hauteur: { _ in hauteur }, hauteurTitre: { _ in 0 }, repere: { $0.id },
            cellule: { x in LigneColonne(x: x) { navigation.choisies[genre] = x.id }.environment(modele).environment(navigation) },
            titre: { _ in EmptyView() })
    }

    private func contenu(_ k: Categorie, _ largeur: CGFloat, cote: CGFloat) -> some View {
        let mesures = HauteursContenu(cote: cote)
        return GrandeListe(
            tranches: [Tranche(id: k.id, lignes: lignes)],
            defilement: droite, largeur: largeur,
            hauteur: { mesures.de($0) }, hauteurTitre: { _ in 0 }, repere: { $0.categorie },
            cellule: { l in VueContenu(ligne: l, cote: cote, serre: true).environment(modele).environment(navigation) },
            titre: { _ in EmptyView() })
    }

    @ToolbarContentBuilder private var barre: some ToolbarContent {
        ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        ToolbarItem(placement: .topBarLeading) { MenuPays(genre: genre, pays: pays) { aller($0) }.environment(modele) }.sharedBackgroundVisibility(.hidden)
        ToolbarItemGroup(placement: .topBarTrailing) {
            MenuAffichage(genre: genre, dansLaBarre: true).environment(modele).environment(navigation)
            Button(genre == .direct ? "Mes chaînes" : "Ma liste", systemImage: "heart") { navigation.aller(genre == .direct ? .favoris : .maListe) }
        }
    }

    /// Un autre pays s’ouvre sur sa première catégorie.
    private func aller(_ r: RayonVu) {
        if let k = modele.rangees(r).first { navigation.choisies[genre] = k.id }
    }

    /// Montre la catégorie choisie ; à défaut, la première du pays que l’on regardait.
    private func suivre() {
        let rayons = modele.etalage.regions(genre).rayons, voulue = navigation.choisies[genre]
        let sien = rayons.first { r in r.categories.contains { $0.id == voulue } }
        guard let r = sien ?? rayons.first(where: { $0.id == pays?.id }) ?? modele.maisons[genre] ?? rayons.first else { return (pays, choisie, categories, lignes) = (nil, nil, [], []) }
        let l = modele.rangees(r)
        guard let k = l.first(where: { $0.id == voulue }) ?? l.first else { return (pays, choisie, categories, lignes) = (nil, nil, [], []) }
        if k.id != choisie?.id {
            droite.enHaut(anime: false)
            // Dans un autre pays, la colonne est refaite et s’ouvre d’elle-même au bon endroit.
            if r.id == pays?.id { gauche.voir(ligne: k.id) }
        }
        (pays, categories, choisie) = (r, l, k)
        lignes = LigneContenu.de(k, modele.etalage, en: .colonnes)
    }
}

/// Un nom, sur deux lignes au plus ; blanc quand c’est lui que l’on regarde.
private struct LigneColonne: View {
    let x: CategorieColonne
    let choisir: () -> Void

    var body: some View {
        Button(action: choisir) {
            HStack(spacing: 4) {
                Text(x.k.titre).font(.velvo(14, x.choisie ? .demi : .moyen)).lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if x.epinglee { Image(systemName: "pin.fill").font(.system(size: 9)).opacity(0.7) }
            }
            .foregroundStyle(x.choisie ? Teinte.encre : .white.opacity(0.88))
            .padding(.leading, 10).padding(.trailing, 6).frame(maxHeight: .infinity)
            .background(x.choisie ? .white : .clear, in: .rect(cornerRadius: 11, style: .continuous))
            .padding(.horizontal, 6).padding(.vertical, 2).contentShape(.rect)
        }
        .buttonStyle(Appui())
        .accessibilityLabel("\(x.k.titre), \(x.k.genre.compter(x.k.nombre))").accessibilityAddTraits(x.choisie ? .isSelected : [])
        .contextMenu { MenuCategorie(k: x.k) }
    }
}
