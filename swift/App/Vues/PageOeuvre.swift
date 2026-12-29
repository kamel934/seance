import SwiftUI
import VelvoCoeur

/// La fiche d’un film ou d’une série.
struct PageOeuvre: View {
    let genre: Genre, id: String
    @Environment(Modele.self) private var modele

    var body: some View {
        if let o = modele.etalage.oeuvre(genre, id) { FicheOeuvre(genre: genre, o: o) } else {
            VStack { Rien(icone: "film", titre: genre == .films ? "Ce film n’est plus là" : "Cette série n’est plus là", detail: genre == .films ? "Ton fournisseur l’a retiré, ou tu as masqué son groupe." : "Ton fournisseur l’a retirée, ou tu as masqué son groupe.") }
                .frame(maxHeight: .infinity).background(Teinte.fond)
        }
    }
}

private struct FicheOeuvre: View {
    let genre: Genre, o: Oeuvre
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation
    @Environment(\.openURL) private var ouvrirAdresse
    @State private var couleur = Teinte.fond
    @State private var saison: Int?
    @State private var versions = false
    @State private var televiseurs = false
    @State private var toutLire = false
    @State private var voisins: (memeGenre: Bool, titres: [Oeuvre]) = (false, [])
    @State private var descendu = false
    @State private var touches = 0

    private var film: Bool { genre == .films }
    private var u: Une { Une(genre: genre, oeuvre: o) }
    private var f: FicheComplete? { modele.fiches[genre, o] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                haut
                VStack(alignment: .leading, spacing: 22) {
                    lancer
                    actions
                    resume
                    if !film { episodes }
                    tableau
                    acteurs
                    if let s = f?.saga, let l = modele.fiches.sagas[s.id], l.count > 1 { rangee(s.nom, l.map { Une(genre: .films, oeuvre: $0) }) }
                    if !voisins.titres.isEmpty { rangee(voisins.memeGenre ? "Dans le même genre" : "Dans la même catégorie", voisins.titres.map { Une(genre: genre, oeuvre: $0) }) }
                }
                .padding(.top, 20)
            }
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden).ignoresSafeArea(edges: .top)
        .background { ZStack { Teinte.fond; LinearGradient(colors: [couleur, couleur.opacity(0.35)], startPoint: .top, endPoint: .bottom) }.ignoresSafeArea() }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 330 } action: { _, oui in withAnimation(.easeOut(duration: 0.2)) { descendu = oui } }
        .navigationBarTitleDisplayMode(.inline).navigationTitle(descendu ? o.titre : "")
        .sheet(isPresented: $versions) { ChoixVersion(cle: Une.cle(genre, o.id), versions: toutesVersions) }
        .sheet(isPresented: $televiseurs) { ChoixTele(media: aLancer) }
        .task(id: o.id) { await charger() }
    }

    private func charger() async {
        if let a = o.affiche {
            Task { if let c = await Images.partage.charger(aLaTaille(a, .affiche), 500, logo: false)?.couleur { withAnimation(.smooth(duration: 0.5)) { couleur = Color(c) } } }
        }
        let r = await modele.fiches.charger(genre, o)
        if !film, saison == nil { saison = aVoir?.episode.saison ?? r.episodes.first?.saison }
        let (e, g, genres) = (modele.etalage, genre, r.fiche.genres ?? [])
        voisins = await Task.detached { [o] in proches(de: o, dans: e.oeuvres(g), categories: e.catalogue.categories.filter { $0.genre == g }, genres: genres) }.value
        if let s = r.saga { await modele.fiches.chargerSaga(s) }
    }

    // MARK: Haut

    @ViewBuilder private var haut: some View {
        let fond = f?.fiche.fond ?? o.fond
        // Sans grande image, l’affiche entière est posée sur son reflet flou.
        let centree = fond == nil && f != nil
        let hauteur: CGFloat = centree ? 470 : 440
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            if centree { Affiche(adresse: o.affiche, titre: o.titre, largeur: 196, rayon: 16).shadow(color: .black.opacity(0.5), radius: 30, y: 18) }
            Text(o.titre).font(.velvo(centree ? 28 : 35, .gras)).tracking(-0.8).lineLimit(4).minimumScaleFactor(0.7).multilineTextAlignment(centree ? .center : .leading)
                .shadow(color: .black.opacity(0.45), radius: 14).frame(maxWidth: .infinity, alignment: centree ? .center : .leading).accessibilityAddTraits(.isHeader)
            infos.frame(maxWidth: .infinity, alignment: centree ? .center : .leading)
        }
        .padding(.horizontal, marge).frame(height: hauteur)
        .background(alignment: .top) {
            Group {
                if let fond { Fond(adresse: fond, taille: .fond, cote: 760) } else { Fond(adresse: o.affiche, taille: .vignette, cote: 200).blur(radius: 34).scaleEffect(1.25) }
            }
            .frame(height: hauteur + 70).frame(maxWidth: .infinity).clipped()
            .overlay(alignment: .top) { LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom).frame(height: 140) }
            .mask { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.38), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
            .visualEffect { c, g in
                // En tirant vers le bas, l’image grandit au lieu de se décoller.
                let y = max(0, g.frame(in: .scrollView).minY)
                return c.scaleEffect(1 + y / g.size.height, anchor: .bottom).offset(y: 0)
            }
        }
    }

    private var infos: some View {
        let duree = f?.fiche.duree.map { Temps.duree($0) }
        let saisons = Set((f?.episodes ?? []).map(\.saison)).count
        return HStack(spacing: 10) {
            if let a = o.annee { Text(String(a)) }
            if film, let duree { Text(duree) } else if saisons > 0 { Text(saisons == 1 ? "1 saison" : "\(saisons) saisons") }
            if let n = f?.fiche.note ?? o.note, n > 0 { Note(n: n) }
            ForEach(o.versions.etiquettes, id: \.self) { Etiquette(texte: $0) }
        }
        .font(.velvo(16, .moyen)).foregroundStyle(.white.opacity(0.88))
    }

    // MARK: Lancer

    private var aVoir: (episode: Episode, position: Double, commence: Bool)? { modele.prefs.avancements.aVoir(f?.episodes ?? [], serie: o.id) }
    private var aLancer: Media? {
        if film { return modele.media(film: o) }
        return aVoir.flatMap { modele.media(serie: o, f?.episodes ?? [], saison: $0.episode.saison, numero: $0.episode.numero) }
    }

    @ViewBuilder private var lancer: some View {
        let a = film ? modele.prefs.avancements["film:\(o.id)"] : aVoir.flatMap { modele.prefs.avancements["serie:\(o.id):\($0.episode.saison):\($0.episode.numero)"] }
        let commence = (a?.position ?? 0) > 0 && a?.vu != true
        VStack(spacing: 12) {
            Button { if let m = aLancer { modele.lecture.lancer(m) } } label: {
                Label {
                    if film { Text(commence ? "Reprendre" : a?.vu == true ? "Revoir" : "Lecture") }
                    else if let e = aVoir { Text("\(e.commence ? "Reprendre" : "Lecture") S\(e.episode.saison) É\(e.episode.numero)") }
                    else { Text(f == nil ? "Les épisodes arrivent" : "Aucun épisode") }
                } icon: { Image(systemName: "play.fill") }
            }
            .buttonStyle(BoutonPlein()).disabled(aLancer == nil).opacity(aLancer == nil ? 0.5 : 1)
            if commence, let a {
                HStack(spacing: 12) {
                    BarreAvancee(part: a.progression)
                    Text(Temps.reste(a.position, a.duree)).font(.velvo(14)).foregroundStyle(Teinte.secondaire).fixedSize()
                }
            }
        }
        .padding(.horizontal, marge)
    }

    private var actions: some View {
        let la = modele.prefs.maListe.contains(u.cle)
        return HStack(alignment: .top, spacing: 0) {
            action(la ? "heart.fill" : "heart", "Ma liste", la ? Teinte.rouge : .white, touches) {
                touches += 1
                withAnimation(.snappy) { modele.prefs.basculerListe(u.cle) }
            }
            .accessibilityAddTraits(la ? .isSelected : [])
            if let b = f?.fiche.bandeAnnonce, let l = URL(string: "https://www.youtube.com/watch?v=\(b)") { action("play.rectangle", "Extrait") { ouvrirAdresse(l) } }
            if film { BoutonTelecharger(m: modele.media(film: o), affiche: o.affiche, nomme: true).frame(maxWidth: .infinity) }
            if toutesVersions.distinctes.count > 1 { action("square.stack", "Version") { versions = true } }
            action("airplay.video", "Télé") { televiseurs = true }
        }
        .padding(.horizontal, marge - 8)
    }

    private func action(_ icone: String, _ nom: String, _ teinte: Color = .white, _ touches: Int = 0, _ faire: @escaping () -> Void) -> some View {
        Button(action: faire) { PastilleAction(icone: icone, nom: nom, teinte: teinte, touches: touches) }.buttonStyle(Appui()).frame(maxWidth: .infinity)
    }

    // MARK: Lire

    @ViewBuilder private var resume: some View {
        if let r = f?.fiche.resume ?? o.resume {
            Text(r).font(.velvo(17)).lineSpacing(4).foregroundStyle(.white.opacity(0.9)).lineLimit(toutLire ? nil : 5)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                .onTapGesture { withAnimation(.snappy) { toutLire.toggle() } }
                .accessibilityHint(toutLire ? "" : "Toucher pour tout lire").padding(.horizontal, marge)
        } else if f == nil { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 10) }
    }

    private var toutesVersions: [Version] { film ? o.versions : (f?.episodes.first { $0.versions.count > 1 } ?? f?.episodes.first)?.versions ?? [] }

    @ViewBuilder private var tableau: some View {
        let x = f?.fiche
        let v = modele.versionChoisie(Une.cle(genre, o.id), toutesVersions) ?? toutesVersions.first
        let lignes: [(String, String)] = [
            ("Genre", (x?.genres ?? o.genres ?? []).joined(separator: ", ")), (film ? "Réalisation" : "Création", x?.realisation ?? ""),
            ("Avec", (f?.acteurs ?? []).isEmpty ? x?.avec ?? "" : ""), ("Version", v.map { [$0.description.langue, $0.description.image].filter { !$0.isEmpty }.joined(separator: ", ") } ?? ""),
        ].filter { !$0.1.isEmpty }
        if !lignes.isEmpty {
            Grid(alignment: .topLeading, horizontalSpacing: 18, verticalSpacing: 10) {
                ForEach(lignes, id: \.0) { l in
                    GridRow {
                        Text(l.0).foregroundStyle(Teinte.secondaire)
                        Text(l.1).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .font(.velvo(16)).padding(.horizontal, marge)
        }
    }

    @ViewBuilder private var acteurs: some View {
        if let l = f?.acteurs, !l.isEmpty {
            Rangee(titre: "Acteurs") {
                ForEach(l) { a in
                    VStack(spacing: 7) {
                        Fond(adresse: a.photo, taille: .vignette, cote: 130).background(Teinte.de(a.nom)).frame(width: 84, height: 84).overlay { if a.photo == nil { Text(a.nom.prefix(1)).font(.velvo(30, .demi)) } }.clipShape(.circle)
                        Text(a.nom).font(.velvo(14, .moyen)).multilineTextAlignment(.center).lineLimit(2)
                        if let r = a.role { Text(r).font(.velvo(13)).foregroundStyle(Teinte.secondaire).multilineTextAlignment(.center).lineLimit(2) }
                    }
                    .frame(width: 98).accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func rangee(_ titre: String, _ l: [Une]) -> some View { Rangee(titre: titre) { ForEach(l) { CarteAffiche(u: $0) } } }

    // MARK: Épisodes

    @ViewBuilder private var episodes: some View {
        if let f, !f.episodes.isEmpty { ListeEpisodes(o: o, f: f, saison: $saison) } else if f?.panne == true {
            Rien(icone: "wifi.exclamationmark", titre: "Les épisodes n’arrivent pas", detail: "Le serveur n’a pas répondu.", bouton: ("Réessayer", { Task { await charger() } }))
        }
    }
}

/// Les épisodes d’une saison, et de quoi en changer.
struct ListeEpisodes: View {
    let o: Oeuvre, f: FicheComplete
    @Binding var saison: Int?
    /// Celui que l’on regarde, sous l’image du lecteur.
    var enCours: String?
    @Environment(Modele.self) private var modele

    var body: some View {
        let saisons = Array(Set(f.episodes.map(\.saison))).sorted(), s = saison ?? saisons.first ?? 1, inedits = modele.suivis.inedits(o.id)
        VStack(alignment: .leading, spacing: 4) {
            if saisons.count > 1 {
                Menu {
                    ForEach(saisons, id: \.self) { n in Button { saison = n } label: { if n == s { Label(nomSaison(n), systemImage: "checkmark") } else { Text(nomSaison(n)) } } }
                } label: {
                    HStack(spacing: 8) {
                        Text(nomSaison(s)).font(.velvo(20, .gras)).tracking(-0.3)
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Teinte.secondaire)
                    }
                    .foregroundStyle(.white).frame(minHeight: 44)
                }
                .padding(.horizontal, marge)
            } else { Text("Épisodes").font(.velvo(20, .gras)).tracking(-0.3).padding(.horizontal, marge).frame(minHeight: 44) }
            LazyVStack(spacing: 2) { ForEach(f.episodes.filter { $0.saison == s }) { e in LigneEpisode(o: o, e: e, tous: f.episodes, nouveau: inedits.contains(e.id), fond: f.fiche.fond ?? o.fond, enCours: e.id == enCours) } }
        }
        .task(id: saison) { if let saison { await modele.fiches.chargerSaison(o, saison) } }
    }
    private func nomSaison(_ n: Int) -> String { n == 0 ? "Hors saison" : "Saison \(n)" }
}

/// Un rond de verre et son nom dessous.
struct PastilleAction: View {
    let icone: String, nom: String
    var teinte = Color.white
    var touches = 0
    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: icone).font(.system(size: 20, weight: .medium)).foregroundStyle(teinte).reagir(touches).frame(width: 52, height: 52).background(.white.opacity(0.13), in: .circle)
            Text(nom).font(.velvo(14)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
        }
        .frame(minWidth: 62).contentShape(.rect)
    }
}

private struct LigneEpisode: View {
    let o: Oeuvre, e: Episode, tous: [Episode]
    let nouveau: Bool
    let fond: String?
    let enCours: Bool
    @Environment(Modele.self) private var modele

    var body: some View {
        let a = modele.prefs.avancements["serie:\(o.id):\(e.saison):\(e.numero)"]
        let m = modele.media(serie: o, tous, saison: e.saison, numero: e.numero)
        HStack(spacing: 0) {
            Button { if let m { modele.lecture.lancer(m) } } label: {
                HStack(alignment: .center, spacing: 12) {
                    Fond(adresse: e.image ?? fond ?? o.affiche, taille: .vignette, cote: 200).background(Teinte.de(o.titre)).frame(width: 112, height: 63)
                        .overlay { Image(systemName: enCours ? "waveform" : "play.fill").font(.system(size: 13, weight: .medium)).frame(width: 30, height: 30).background(.black.opacity(0.45), in: .circle) }
                        .overlay(alignment: .bottom) { if let a, a.position > 0 { BarreAvancee(part: a.progression).padding(6) } }
                        .clipShape(.rect(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(e.numero). \(e.titre ?? "Épisode \(e.numero)")").font(.velvo(16, .demi)).lineLimit(2).multilineTextAlignment(.leading)
                        HStack(spacing: 7) {
                            if a?.vu == true { Image(systemName: "checkmark.circle.fill").font(.system(size: 14)).accessibilityLabel("Vu") }
                            if let a, a.position > 0, a.duree > 0 { Text(Temps.reste(a.position, a.duree)) } else if let d = e.duree { Text(Temps.duree(d)) }
                            if nouveau { Etiquette(texte: "Nouveau", pleine: true) }
                        }
                        .font(.velvo(14)).foregroundStyle(Teinte.secondaire)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(Appui()).accessibilityAddTraits(enCours ? .isSelected : [])
            if let m { BoutonTelecharger(m: m, affiche: o.affiche, nomme: false) }
        }
        .padding(.leading, 12).padding(.vertical, 5)
        .background(enCours ? .white.opacity(0.12) : .clear, in: .rect(cornerRadius: 14, style: .continuous))
        .padding(.leading, marge - 12).padding(.trailing, 8)
        .contextMenu {
            Button(a?.vu == true ? "Marquer comme non vu" : "Marquer comme vu", systemImage: a?.vu == true ? "eye.slash" : "eye") {
                guard let m, let r = m.repere else { return }
                if a?.vu == true { modele.prefs.avancements[r.cle] = nil } else { modele.prefs.avancements.noter(r, 100, 100, date: Date(), suivant: m.suivant) }
            }
        }
    }
}

/// Télécharger, suivre, mettre en pause : toujours le même bouton.
struct BoutonTelecharger: View {
    let m: Media
    let affiche: String?
    let nomme: Bool
    @Environment(Modele.self) private var modele
    @State private var retirer = false

    var body: some View {
        let t = modele.telechargements.file.trouver(m.cle)
        Button { if t?.etat == .fini { retirer = true } else { withAnimation(.snappy) { modele.telechargements.basculer(m, affiche: affiche) } } } label: {
            if nomme {
                VStack(spacing: 7) {
                    icone(t, 20).frame(width: 52, height: 52).background(.white.opacity(0.13), in: .circle)
                    Text(nom(t)).font(.velvo(14)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).monospacedDigit()
                }
                .frame(minWidth: 62).contentShape(.rect)
            } else { icone(t, 19).foregroundStyle(t == nil ? .white.opacity(0.55) : .white).frame(width: 44, height: 60).contentShape(.rect) }
        }
        .buttonStyle(Appui()).accessibilityLabel(nom(t) + (nomme ? "" : ", \(m.sousTitre ?? m.titre)"))
        .confirmationDialog("Retirer de l’iPhone ?", isPresented: $retirer, titleVisibility: .visible) { Button("Retirer", role: .destructive) { withAnimation(.snappy) { modele.telechargements.file.retirer(m.cle) } } }
    }

    @ViewBuilder private func icone(_ t: Telechargement?, _ taille: CGFloat) -> some View {
        switch t?.etat {
        case nil: Image(systemName: "arrow.down.to.line").font(.system(size: taille, weight: .medium))
        case .fini: Image(systemName: "checkmark").font(.system(size: taille, weight: .semibold))
        case .echec: Image(systemName: "exclamationmark.triangle").font(.system(size: taille, weight: .medium))
        case .attente, .cours, .pause:
            ZStack {
                Circle().stroke(.white.opacity(0.25), lineWidth: 2.5)
                Circle().trim(from: 0, to: max(0.02, t?.progression ?? 0)).stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                Image(systemName: t?.etat == .pause ? "arrow.down" : "pause.fill").font(.system(size: taille * 0.5, weight: .bold))
            }
            .frame(width: taille * 1.35, height: taille * 1.35)
        }
    }

    private func nom(_ t: Telechargement?) -> String {
        switch t?.etat {
        case nil: "Télécharger"
        case .attente: "En attente"
        case .cours: "\(Int((t?.progression ?? 0) * 100)) %"
        case .pause: "En pause"
        case .fini: "Téléchargé"
        case .echec: "Réessayer"
        }
    }
}

/// Langue et image, quand le même titre existe plusieurs fois chez le fournisseur.
struct ChoixVersion: View {
    let cle: String
    let versions: [Version]
    @Environment(Modele.self) private var modele
    @Environment(\.dismiss) private var fermer

    var body: some View {
        let actuelle = modele.versionChoisie(cle, versions) ?? versions.first, l = versions.distinctes
        NavigationStack {
            List {
                ForEach(l, id: \.signature) { v in
                    Button {
                        modele.prefs.versions[cle] = v.signature
                        fermer()
                    } label: { LigneChoix(l.nommer(v, source: modele.nomSource), v.signature == actuelle?.signature) }
                    .accessibilityAddTraits(v.signature == actuelle?.signature ? .isSelected : []).listRowBackground(Color.white.opacity(0.07))
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Version").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer", systemImage: "xmark") { fermer() } } }
        }
        .presentationDetents([.medium, .large]).preferredColorScheme(.dark)
    }
}

/// Un choix parmi d’autres : son nom, ce qui le précise, et une coche pour celui qui est pris.
struct LigneChoix: View {
    let nom: String
    let detail: String
    let active: Bool
    init(_ n: (nom: String, detail: String), _ active: Bool) {
        nom = n.nom
        detail = n.detail
        self.active = active
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(nom).font(.velvo(17, active ? .demi : .normal))
            if !detail.isEmpty { Text(detail).font(.velvo(15)).foregroundStyle(Teinte.secondaire) }
            Spacer()
            if active { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)) }
        }
        .foregroundStyle(.white).frame(minHeight: 44).contentShape(.rect)
    }
}
