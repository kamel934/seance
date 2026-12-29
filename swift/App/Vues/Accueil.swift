import SwiftUI
import VelvoCoeur

struct Accueil: View {
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation
    @State private var couleur = Teinte.fond
    @State private var descendu = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 32) {
                VStack(spacing: 14) {
                    enTete
                    if modele.vitrine.une.isEmpty { if modele.vide { attente } } else { Vedette(titres: modele.vitrine.une, couleur: $couleur) }
                }
                reprendre
                nouveaux
                RangeeDirects()
                RangeeSoir()
                maListe
                surLIphone
                affiches("Nouveaux films", .films, modele.vitrine.films)
                affiches("Nouvelles séries", .series, modele.vitrine.series)
                categories
            }
            .padding(.bottom, 28)
            .background(alignment: .top) {
                // La couleur de l’affiche monte derrière l’heure, et se fond dans la page.
                VStack(spacing: 0) {
                    couleur.frame(height: 700)
                    LinearGradient(colors: [couleur, Teinte.fond], startPoint: .top, endPoint: .bottom).frame(height: 780)
                }
                .offset(y: -700)
            }
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 40 } action: { _, oui in withAnimation(.easeOut(duration: 0.2)) { descendu = oui } }
        .background(Teinte.fond)
        .overlay(alignment: .top) { VoileHeure().opacity(descendu ? 1 : 0) }
        .toolbarVisibility(.hidden, for: .navigationBar).navigationTitle("Accueil")
        .refreshable { for s in modele.sources { await modele.actualiser(s).value } }
    }

    private var enTete: some View {
        HStack(spacing: 11) {
            Image("Logo").resizable().scaledToFit().frame(width: 34, height: 34).accessibilityHidden(true)
            Text("Velvo").font(.velvo(26, .gras)).tracking(-0.6).accessibilityAddTraits(.isHeader)
            Spacer()
            BoutonRond(icone: "gearshape", nom: "Réglages") { navigation.aller(.reglages) }
        }
        .padding(.horizontal, marge).padding(.top, 6)
    }

    @ViewBuilder private var attente: some View {
        Group {
            if modele.chargement {
                VStack(spacing: 16) {
                    ProgressView().controlSize(.large)
                    Text("Ton catalogue arrive").font(.velvo(17)).foregroundStyle(Teinte.secondaire)
                }
                .frame(maxWidth: .infinity)
            } else {
                Rien(icone: "wifi.exclamationmark", titre: "Rien à montrer pour l’instant", detail: modele.erreur ?? "Ta source est vide.", bouton: ("Réessayer", { modele.sources.forEach { modele.actualiser($0) } }))
            }
        }
        .padding(.top, 180)
    }

    // MARK: Rangées

    @ViewBuilder private var reprendre: some View {
        let l = modele.prefs.avancements.aReprendre.filter { modele.etalage.oeuvre($0.repere.genre == .film ? .films : .series, $0.repere.id) != nil || modele.telechargements.file.trouver($0.repere.cle)?.etat == .fini }.prefix(20)
        if !l.isEmpty { Rangee(titre: "Reprendre") { ForEach(Array(l)) { CarteReprise(a: $0) } } }
    }

    @ViewBuilder private var nouveaux: some View {
        let l = modele.suivis.nouveautes
        if !l.isEmpty { Rangee(titre: "Nouveaux épisodes") { ForEach(l, id: \.serie.id) { CarteAffiche(u: Une(genre: .series, oeuvre: $0.serie), mention: direInedits($0.episodes)) } } }
    }

    @ViewBuilder private var maListe: some View {
        let l = modele.maListe
        if !l.isEmpty { Rangee(titre: "Ma liste", voir: { navigation.aller(.maListe) }) { ForEach(l.prefix(20)) { CarteAffiche(u: $0) } } }
    }

    @ViewBuilder private var surLIphone: some View {
        let l = modele.telechargements.file.liste
        if !l.isEmpty { Rangee(titre: "Sur l’iPhone", voir: { navigation.aller(.telechargements) }) { ForEach(l.reversed()) { CarteTelechargement(t: $0) } } }
    }

    @ViewBuilder private func affiches(_ titre: String, _ g: Genre, _ l: [Oeuvre]) -> some View {
        if !l.isEmpty { Rangee(titre: titre, voir: { navigation.ouvrir(g == .films ? .films : .series) }) { ForEach(l) { CarteAffiche(u: Une(genre: g, oeuvre: $0)) } } }
    }

    @ViewBuilder private var categories: some View {
        let epinglees = modele.prefs.epinglees.compactMap(modele.etalage.categorie)
        let l = epinglees.isEmpty ? Genre.allCases.flatMap { modele.maisons[$0].map { Array(modele.rangees($0).prefix(3)) } ?? [] } : epinglees
        if !l.isEmpty { Rangee(titre: epinglees.isEmpty ? "Catégories" : "Mes catégories") { ForEach(l) { CarteCategorie(k: $0) } } }
    }
}

/// Les favorites, la dernière chaîne regardée, puis les premières du pays.
private struct RangeeDirects: View {
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    var body: some View {
        let l = chaines
        if !l.isEmpty { Rangee(titre: "En direct maintenant", voir: { navigation.ouvrir(.direct) }) { ForEach(l) { c in CarteChaine(c: c, groupe: modele.prefs.chainesFavorites.contains(c.id) ? .favoris : .toutes) } } }
    }

    private var chaines: [Chaine] {
        let p = modele.prefs, e = modele.etalage
        var l = p.chainesFavorites.compactMap(e.chaine)
        if let d = p.derniereChaine.flatMap(e.chaine), !l.contains(where: { $0.id == d.id }) { l.insert(d, at: 0) }
        if l.count < 14, let m = modele.maisons[.direct] { for c in e.chaines(m) where c.logo != nil && !c.adulte && !l.contains(where: { $0.id == c.id }) { l.append(c); if l.count == 14 { break } } }
        return Array(l.prefix(20))
    }
}

private struct RangeeSoir: View {
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation
    @State private var soir = Soiree()

    var body: some View {
        Group {
            let l = Array(soir.matchs.prefix(6)) + soir.programmes.prefix(10)
            if !l.isEmpty { Rangee(titre: "Ce soir", voir: { navigation.aller(.ceSoir) }) { ForEach(l) { CarteSoir(d: $0) } } } else { Color.clear.frame(height: 0) }
        }
        .modifier(SuivreSoir(chaines: 16, sport: 10, soir: $soir))
    }
}

/// Cinq affiches en grand, entières ; la page prend la couleur de celle que l’on regarde.
struct Vedette: View {
    /// Le plus grand côté de l’affiche, un peu au-dessus de sa taille.
    static let cote: CGFloat = 640
    let titres: [Une]
    @Binding var couleur: Color
    @State private var ici: String?
    @State private var ecran: CGFloat = 440
    @State private var touches = 0
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    private let largeur: CGFloat = 308
    private var u: Une? { titres.first { $0.id == ici } ?? titres.first }

    var body: some View {
        VStack(spacing: 18) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 16) {
                    ForEach(titres) { u in
                        affiche(u).scrollTransition { c, p in c.scaleEffect(1 - 0.09 * abs(p.value)).opacity(1 - 0.4 * abs(p.value)) }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max(marge, (ecran - largeur) / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).scrollClipDisabled().scrollPosition(id: $ici)
            .frame(height: largeur * 1.5)
            if let u { legende(u) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { ecran = $0 }
        .sensoryFeedback(.selection, trigger: ici)
        .task(id: u?.id) {
            guard let u else { return }
            if let a = u.oeuvre.affiche, let c = await Images.partage.charger(aLaTaille(a, .affiche), 500, logo: false)?.couleur, !Task.isCancelled { withAnimation(.smooth(duration: 0.6)) { couleur = Color(c) } }
            // La fiche se prépare pendant que l’on regarde.
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { await modele.fiches.charger(u.genre, u.oeuvre) }
        }
    }

    private func affiche(_ u: Une) -> some View {
        Button { navigation.aller(.oeuvre(u.genre, u.oeuvre.id)) } label: {
            ZStack {
                Affiche(adresse: u.oeuvre.affiche, titre: u.oeuvre.titre, largeur: largeur, rayon: 22)
                Fond(adresse: u.oeuvre.affiche, cote: Self.cote).frame(width: largeur, height: largeur * 1.5).clipShape(.rect(cornerRadius: 22))
            }
            .shadow(color: .black.opacity(0.4), radius: 26, y: 16)
        }
        .buttonStyle(Appui()).accessibilityLabel(u.oeuvre.titre).contextMenu { MenuOeuvre(u: u) }
    }

    private func legende(_ u: Une) -> some View {
        let o = u.oeuvre, la = modele.prefs.maListe.contains(u.cle)
        let genres = (modele.fiches[u.genre, o]?.fiche.genres ?? o.genres ?? []).prefix(2).joined(separator: ", ")
        return VStack(spacing: 5) {
            Text(o.titre).font(.velvo(25, .gras)).tracking(-0.5).lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 10) {
                if let a = o.annee { Text(String(a)) }
                if !genres.isEmpty { Text(genres).lineLimit(1) } else if u.genre == .series { Text("Série") }
                if let n = o.note, n > 0 { Note(n: n) }
            }
            .font(.velvo(16, .moyen)).foregroundStyle(.white.opacity(0.8)).frame(minHeight: 22)
            HStack(spacing: 10) {
                Button { Task { await modele.lecture.oeuvre(u) } } label: { Label("Lecture", systemImage: "play.fill") }.buttonStyle(BoutonPlein())
                Button {
                    touches += 1
                    withAnimation(.snappy) { modele.prefs.basculerListe(u.cle) }
                } label: {
                    Image(systemName: la ? "heart.fill" : "heart").font(.system(size: 21, weight: .medium)).foregroundStyle(la ? Teinte.rouge : .white).reagir(touches).frame(width: 54, height: 54).contentShape(.circle)
                }
                .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel(la ? "Retirer de Ma liste" : "Ajouter à Ma liste")
            }
            .frame(width: largeur).padding(.top, 10)
        }
        .padding(.horizontal, marge).frame(maxWidth: .infinity).id(u.id).transition(.opacity).animation(.easeOut(duration: 0.2), value: u.id)
    }
}
