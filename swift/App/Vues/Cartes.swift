import SwiftUI
import VelvoCoeur

/// Un titre, et des cartes qui défilent sous lui.
struct Rangee<C: View>: View {
    let titre: String
    var voir: (() -> Void)?
    @ViewBuilder let contenu: () -> C

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let voir {
                Button(action: voir) {
                    HStack(spacing: 7) {
                        Text(titre).font(.velvo(22, .gras)).tracking(-0.3)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(Teinte.secondaire)
                    }
                    .frame(minHeight: 32).contentShape(.rect)
                }
                .buttonStyle(.plain).padding(.horizontal, marge)
            } else { Text(titre).font(.velvo(22, .gras)).tracking(-0.3).padding(.horizontal, marge).accessibilityAddTraits(.isHeader) }
            ScrollView(.horizontal) { LazyHStack(alignment: .top, spacing: 12) { contenu() }.padding(.horizontal, marge) }
                .scrollIndicators(.hidden).scrollClipDisabled()
        }
    }
}

/// Ce que l’on peut faire d’un film ou d’une série sans l’ouvrir.
struct MenuOeuvre: View {
    let u: Une
    @Environment(Modele.self) private var modele
    var body: some View {
        let la = modele.prefs.maListe.contains(u.cle)
        Button("Lecture", systemImage: "play") { Task { await modele.lecture.oeuvre(u) } }
        Button(la ? "Retirer de Ma liste" : "Ajouter à Ma liste", systemImage: la ? "bookmark.slash" : "bookmark") { modele.prefs.basculerListe(u.cle) }
    }
}

/// Une affiche qui mène à sa fiche.
struct CarteAffiche: View {
    let u: Une
    var largeur: CGFloat = 124
    var mention: String?
    @Environment(Navigation.self) private var navigation

    var body: some View {
        Button { navigation.aller(.oeuvre(u.genre, u.oeuvre.id)) } label: {
            Affiche(adresse: u.oeuvre.affiche, titre: u.oeuvre.titre, largeur: largeur)
                .overlay(alignment: .bottomLeading) { if let mention { Etiquette(texte: mention, pleine: true).padding(7) } }
        }
        .buttonStyle(Appui()).accessibilityLabel([u.oeuvre.titre, mention].compactMap { $0 }.joined(separator: ", ")).contextMenu { MenuOeuvre(u: u) }
    }
}

/// La même dans une grille, avec son titre et son année.
struct CaseOeuvre: View {
    let u: Une
    let largeur: CGFloat
    @Environment(Navigation.self) private var navigation

    var body: some View {
        Button { navigation.aller(.oeuvre(u.genre, u.oeuvre.id)) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Affiche(adresse: u.oeuvre.affiche, titre: u.oeuvre.titre, largeur: largeur)
                Text(u.oeuvre.titre).font(.velvo(15, .moyen)).lineLimit(1)
                HStack(spacing: 8) {
                    if let a = u.oeuvre.annee { Text(String(a)) }
                    if let n = u.oeuvre.note, n > 0 { Note(n: n) }
                }
                .font(.velvo(14)).foregroundStyle(Teinte.secondaire).frame(minHeight: 18)
            }
            .frame(width: largeur, alignment: .leading)
        }
        .buttonStyle(Appui()).contextMenu { MenuOeuvre(u: u) }
    }
}

/// Une grille d’affiches sur trois colonnes.
struct GrilleOeuvres: View {
    let l: [Une]
    var body: some View {
        GeometryReader { g in
            let largeur = ((g.size.width - 2 * marge - 24) / 3).rounded(.down)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(largeur), spacing: 12, alignment: .top), count: 3), spacing: 20) { ForEach(l) { CaseOeuvre(u: $0, largeur: largeur) } }
                    .padding(.vertical, 12).frame(maxWidth: .infinity)
            }
        }
    }
}

/// Un film ou un épisode commencé.
struct CarteReprise: View {
    let a: Avancement
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    private var ouvrir: Lieu { .oeuvre(a.repere.genre == .film ? .films : .series, a.repere.id) }

    var body: some View {
        let r = a.repere
        Button { Task { await modele.lecture.reprendre(r) } } label: {
            VStack(alignment: .leading, spacing: 8) {
                Fond(adresse: r.image, taille: .affiche, cote: 300).background(Teinte.de(r.titre)).frame(width: 256, height: 144)
                    .overlay { Image(systemName: "play.fill").font(.system(size: 20)).frame(width: 48, height: 48).background(.black.opacity(0.45), in: .circle) }
                    .overlay(alignment: .bottom) { if a.position > 0 { BarreAvancee(part: a.progression).padding(10) } }
                    .clipShape(.rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.titre).font(.velvo(16, .demi)).lineLimit(1)
                    Text(detail).font(.velvo(14)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                }
            }
            .frame(width: 256, alignment: .leading)
        }
        .buttonStyle(Appui()).accessibilityLabel("\(r.titre), \(detail)")
        .contextMenu {
            Button("Voir la fiche", systemImage: "info.circle") { navigation.aller(ouvrir) }
            Button("Retirer d’ici", systemImage: "xmark") { withAnimation(.snappy) { modele.prefs.oublierReprise(r) } }
        }
    }

    private var detail: String {
        let reste = a.position > 0 && a.duree > 0 ? Temps.reste(a.position, a.duree) : nil
        guard let s = a.repere.saison, let n = a.repere.numero else { return reste?.majuscule ?? "Reprendre" }
        return ["S\(s) É\(n)", reste ?? a.repere.titreEpisode].compactMap { $0 }.joined(separator: ", ")
    }
}

/// Une chaîne et ce qui y passe en ce moment.
struct CarteChaine: View {
    let c: Chaine
    let groupe: Groupe
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    var body: some View {
        let p = modele.guide.enCours(c)
        Button { modele.lecture.chaine(c, dans: groupe) } label: {
            VStack(alignment: .leading, spacing: 8) {
                TuileLogo(adresse: c.logo, nom: c.nom, largeur: 192, hauteur: 108, rayon: 14)
                    .overlay(alignment: .bottom) { if let p { BarreAvancee(part: modele.maintenant.timeIntervalSince(p.debut) / max(1, p.duree), couleur: Teinte.rouge).padding(10) } }
                VStack(alignment: .leading, spacing: 1) {
                    Text(p?.titre ?? c.nom).font(.velvo(16, .demi)).lineLimit(1)
                    Text(p.map { "\(c.nom), jusqu’à \(Temps.heure($0.fin))" } ?? "En direct").font(.velvo(14)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                }
            }
            .frame(width: 192, alignment: .leading)
        }
        .buttonStyle(Appui())
        .contextMenu {
            Button("Programme", systemImage: "list.bullet") { navigation.aller(.chaine(c.id)) }
            let favorite = modele.prefs.chainesFavorites.contains(c.id)
            Button(favorite ? "Retirer de mes chaînes" : "Ajouter à mes chaînes", systemImage: favorite ? "heart.slash" : "heart") { modele.prefs.basculerFavorite(c.id) }
        }
        .task(id: c.id) { modele.guide.demander(c) }
    }
}

/// Un programme de la soirée.
struct CarteSoir: View {
    let d: Diffuse
    @Environment(Modele.self) private var modele

    var body: some View {
        Button { modele.lecture.chaine(d.chaine, dans: .toutes) } label: {
            VStack(alignment: .leading, spacing: 8) {
                VignetteProgramme(d: d, largeur: 192, hauteur: 108)
                VStack(alignment: .leading, spacing: 1) {
                    Text(d.programme.titre).font(.velvo(16, .demi)).lineLimit(1)
                    Text("\(d.programme.debut <= modele.maintenant ? "En ce moment" : Temps.heure(d.programme.debut)), \(d.chaine.nom)").font(.velvo(14)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                }
            }
            .frame(width: 192, alignment: .leading)
        }
        .buttonStyle(Appui()).contextMenu { BoutonRappel(d: d) }
    }
}

/// L’affiche du film s’il est au catalogue, avec le logo de la chaîne ; sinon le logo seul.
struct VignetteProgramme: View {
    let d: Diffuse
    let largeur: CGFloat, hauteur: CGFloat
    @Environment(Modele.self) private var modele

    var body: some View {
        if let a = modele.etalage.affiche(titre: d.programme.titre) {
            Fond(adresse: a, taille: .affiche, cote: largeur * 1.5).background(Teinte.de(d.programme.titre)).frame(width: largeur, height: hauteur)
                .overlay(alignment: .topLeading) { TuileLogo(adresse: d.chaine.logo, nom: d.chaine.nom, largeur: largeur * 0.27, hauteur: hauteur * 0.3, rayon: 7).padding(8) }
                .clipShape(.rect(cornerRadius: 14)).accessibilityHidden(true)
        } else { TuileLogo(adresse: d.chaine.logo, nom: d.chaine.nom, largeur: largeur, hauteur: hauteur, rayon: 14) }
    }
}

struct BoutonRappel: View {
    let d: Diffuse
    @Environment(Modele.self) private var modele
    var body: some View {
        if d.programme.debut > modele.maintenant {
            let prevu = modele.rappels.prevu(d)
            Button(prevu ? "Ne plus me rappeler" : "Me rappeler", systemImage: prevu ? "bell.slash" : "bell") { modele.rappels.basculer(d) }
        }
    }
}

/// Une catégorie en grand, avec son image.
struct CarteCategorie: View {
    let k: Categorie
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    var body: some View {
        let images = modele.etalage.images(k.id)
        Button { navigation.ouvrir(k) } label: {
            VStack(alignment: .leading, spacing: 8) {
                if k.genre == .direct { TuileLogo(adresse: images.first, nom: k.court, largeur: 156, hauteur: 96, rayon: 14) } else {
                    HStack(spacing: 3) { ForEach(0..<3, id: \.self) { i in Fond(adresse: images.indices.contains(i) ? images[i] : nil, taille: .vignette, cote: 120).background(Teinte.surface) } }
                        .frame(width: 156, height: 96).clipShape(.rect(cornerRadius: 14))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(k.court.isEmpty ? k.nom : k.court).font(.velvo(16, .demi)).lineLimit(1)
                    Text([k.nomRayon.isEmpty ? k.prefixe : k.nomRayon, k.genre.compter(k.nombre)].compactMap { $0 }.joined(separator: ", ")).font(.velvo(14)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                }
            }
            .frame(width: 156, alignment: .leading)
        }
        .buttonStyle(Appui())
    }
}

extension String {
    var majuscule: String { prefix(1).uppercased() + dropFirst() }
}
