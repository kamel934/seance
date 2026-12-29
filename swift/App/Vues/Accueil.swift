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
        .overlay(alignment: .top) { Color.clear.frame(height: 0).background(.ultraThinMaterial, ignoresSafeAreaEdges: .top).opacity(descendu ? 1 : 0).accessibilityHidden(true) }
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

/// Cinq titres en grand ; la page prend la couleur de celui que l’on regarde.
private struct Vedette: View {
    let titres: [Une]
    @Binding var couleur: Color
    @State private var ici: String?

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(titres) { u in
                        UneEnGrand(u: u).containerRelativeFrame(.horizontal)
                            .scrollTransition { c, p in c.scaleEffect(p.isIdentity ? 1 : 0.95).opacity(p.isIdentity ? 1 : 0.55) }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 26, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).scrollClipDisabled().scrollPosition(id: $ici)
            HStack(spacing: 7) { ForEach(titres) { u in Capsule().fill(.white.opacity(u.id == (ici ?? titres.first?.id) ? 1 : 0.35)).frame(width: u.id == (ici ?? titres.first?.id) ? 18 : 6, height: 6) } }
                .animation(.snappy, value: ici).accessibilityHidden(true)
        }
        .task(id: ici ?? titres.first?.id) {
            let u = titres.first { $0.id == ici } ?? titres.first
            guard let a = u?.oeuvre.affiche, let c = await Images.partage.charger(aLaTaille(a, .affiche), 500, logo: false)?.couleur, !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.6)) { couleur = Color(c) }
        }
    }
}

private struct UneEnGrand: View {
    let u: Une
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    var body: some View {
        let o = u.oeuvre, la = modele.prefs.maListe.contains(u.cle)
        let genres = (modele.fiches[u.genre, o]?.fiche.genres ?? o.genres ?? []).prefix(2).joined(separator: ", ")
        Button { navigation.aller(.oeuvre(u.genre, o.id)) } label: {
            ZStack {
                Teinte.de(o.titre)
                Fond(adresse: o.affiche, taille: .affiche, cote: 500)
                Fond(adresse: o.affiche, taille: .plein, cote: 640)
                LinearGradient(stops: [.init(color: .clear, location: 0.46), .init(color: .black.opacity(0.62), location: 0.74), .init(color: .black.opacity(0.9), location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .aspectRatio(2 / 3, contentMode: .fit)
        }
        .buttonStyle(Appui()).accessibilityLabel(o.titre)
        .overlay(alignment: .bottom) {
            VStack(spacing: 6) {
                Text(o.titre).font(.velvo(27, .gras)).tracking(-0.5).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).shadow(color: .black.opacity(0.5), radius: 10)
                HStack(spacing: 10) {
                    if let a = o.annee { Text(String(a)) }
                    if !genres.isEmpty { Text(genres).lineLimit(1) } else if u.genre == .series { Text("Série") }
                    if let n = o.note, n > 0 { Note(n: n) }
                }
                .font(.velvo(15, .moyen)).foregroundStyle(.white.opacity(0.86))
                HStack(spacing: 10) {
                    Button { Task { await modele.lecture.oeuvre(u) } } label: { Label("Lecture", systemImage: "play.fill") }.buttonStyle(BoutonPlein())
                    Button { withAnimation(.snappy) { modele.prefs.basculerListe(u.cle) } } label: {
                        Image(systemName: la ? "checkmark" : "plus").font(.system(size: 20, weight: .semibold)).contentTransition(.symbolEffect(.replace)).frame(width: 54, height: 54).contentShape(.circle)
                    }
                    .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel(la ? "Retirer de Ma liste" : "Ajouter à Ma liste").sensoryFeedback(.impact(weight: .light), trigger: la)
                }
                .padding(.top, 8)
            }
            .padding(18)
        }
        .clipShape(.rect(cornerRadius: 26))
        .shadow(color: .black.opacity(0.35), radius: 24, y: 14)
        .contextMenu { MenuOeuvre(u: u) }
        .task(id: u.id) { await modele.fiches.charger(u.genre, o) }
    }
}
