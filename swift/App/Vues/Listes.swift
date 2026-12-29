import SwiftUI
import VelvoCoeur

extension Tri {
    var nom: String { switch self { case .ajout: "Derniers ajouts"; case .nom: "De A à Z"; case .annee: "Année de sortie"; case .note: "Meilleures notes" } }
}

/// Tous les titres d’une catégorie, en grille.
struct PageTout: View {
    let genre: Genre, id: String
    @Environment(Modele.self) private var modele
    @State private var l: [Une] = []
    @State private var pret = false

    var body: some View {
        @Bindable var prefs = modele.prefs
        let k = modele.etalage.categorie(id)
        Group {
            if pret, l.isEmpty { Rien(icone: "film", titre: "Cette catégorie est vide", detail: "Ton fournisseur l’a peut-être renommée.").frame(maxHeight: .infinity) } else { GrilleOeuvres(l: l) }
        }
        .background(Teinte.fond)
        .navigationTitle(k.map { $0.court.isEmpty ? $0.nom : $0.court } ?? "").navigationSubtitle(k.map { genre.compter($0.nombre) } ?? "").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Ranger", systemImage: "arrow.up.arrow.down") { Picker("Ranger", selection: $prefs.tri) { ForEach(Tri.allCases, id: \.self) { Text($0.nom).tag($0) } } }
            }
        }
        .task(id: "\(prefs.tri.rawValue)\(modele.etalage.catalogue.date)") {
            let (e, tri, g, k) = (modele.etalage, prefs.tri, genre, id)
            let r = await Task.detached(priority: .userInitiated) { () -> [Une] in
                var tous: [Oeuvre] = e.oeuvres(categorie: k)
                if tri != .ajout { tous = tous.triees(tri) }
                return tous.map { Une(genre: g, oeuvre: $0) }
            }.value
            if !Task.isCancelled { (l, pret) = (r, true) }
        }
    }
}

struct MaListe: View {
    @Environment(Modele.self) private var modele
    var body: some View {
        let l = modele.maListe
        Group {
            if l.isEmpty { Rien(icone: "heart", titre: "Ta liste est vide", detail: "Touche le cœur d’un film ou d’une série pour le retrouver ici.").frame(maxHeight: .infinity) } else { GrilleOeuvres(l: l) }
        }
        .background(Teinte.fond).navigationTitle("Ma liste").navigationBarTitleDisplayMode(.inline)
    }
}

/// Les chaînes favorites, dans l’ordre que l’on veut.
struct MesChaines: View {
    @Environment(Modele.self) private var modele
    @State private var range = EditMode.inactive

    var body: some View {
        let l = modele.chaines(.favoris)
        Group {
            if l.isEmpty { Rien(icone: "heart", titre: "Aucune chaîne favorite", detail: "Touche le cœur d’une chaîne pour la retrouver ici.").frame(maxHeight: .infinity) } else {
                List {
                    ForEach(l) { c in
                        LigneChaine(c: c) { modele.lecture.chaine(c, dans: .favoris) }.frame(height: agrandi(80))
                            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                    .onMove { de, a in
                        var ids = l.map(\.id)
                        ids.move(fromOffsets: de, toOffset: a)
                        // Celles d’une source masquée gardent leur place après les autres.
                        modele.prefs.chainesFavorites = ids + modele.prefs.chainesFavorites.filter { !ids.contains($0) }
                    }
                    .onDelete { i in for c in i.map({ l[$0].id }) { modele.prefs.basculerFavorite(c) } }
                }
                .listStyle(.plain).scrollContentBackground(.hidden).environment(\.editMode, $range)
            }
        }
        .background(Teinte.fond).navigationTitle("Mes chaînes").navigationBarTitleDisplayMode(.inline)
        .toolbar { if l.count > 1 { ToolbarItem(placement: .topBarTrailing) { Button(range == .active ? "Terminé" : "Ranger") { withAnimation(.snappy) { range = range == .active ? .inactive : .active } } } } }
    }
}

// MARK: - Programmes

/// Le programme d’une chaîne, jour par jour, et ce que l’on peut encore revoir.
struct PageChaine: View {
    let id: String
    @Environment(Modele.self) private var modele
    @State private var revoir = false
    @State private var passes: [(programme: Programme, adresse: String)]?
    @State private var echec = false

    var body: some View {
        if let c = modele.etalage.chaine(id) { page(c) } else { Rien(icone: "tv", titre: "Cette chaîne n’est plus là", detail: "Ton fournisseur l’a retirée, ou sa source est masquée.").frame(maxHeight: .infinity).background(Teinte.fond) }
    }

    private func page(_ c: Chaine) -> some View {
        let favorite = modele.prefs.chainesFavorites.contains(c.id)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 16) {
                    TuileLogo(adresse: c.logo, nom: c.nom, largeur: 200, hauteur: 118, rayon: 20)
                    Text(c.nom).font(.velvo(28, .gras)).tracking(-0.6).multilineTextAlignment(.center)
                    Button { modele.lecture.chaine(c, dans: .toutes) } label: { Label("Regarder", systemImage: "play.fill") }.buttonStyle(BoutonPlein())
                    if (c.rejeu ?? 0) > 0 { Picker("Programmes", selection: $revoir) { Text("À venir").tag(false); Text("À revoir").tag(true) }.pickerStyle(.segmented) }
                }
                .padding(.horizontal, marge).padding(.vertical, 12)
                if revoir { aRevoir(c) } else { aVenir(c) }
            }
            .padding(.bottom, 30)
        }
        .background(Teinte.fond).navigationTitle(c.nom).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(favorite ? "Retirer de mes chaînes" : "Ajouter à mes chaînes", systemImage: favorite ? "heart.fill" : "heart") { modele.prefs.basculerFavorite(c.id) }.tint(favorite ? Teinte.rouge : .white) } }
        .task { modele.guide.demander(c) }
        .task(id: revoir) {
            guard revoir, passes == nil else { return }
            do { passes = try await modele.guide.aRevoir(c) } catch { echec = true }
        }
    }

    @ViewBuilder private func aVenir(_ c: Chaine) -> some View {
        let l = modele.guide.de(c).filter { $0.fin > modele.maintenant }
        if l.isEmpty { Rien(icone: "calendar", titre: "Pas de programme", detail: "Ton fournisseur ne donne pas le guide de cette chaîne.").padding(.top, 40) }
        ForEach(jours(l.map { ($0, nil) }), id: \.jour) { j in
            titre(j.jour)
            ForEach(j.programmes, id: \.0.debut) { p, _ in
                let d = Diffuse(chaine: c, programme: p)
                LigneProgramme(p: p, enCours: p.debut <= modele.maintenant) { if p.debut <= modele.maintenant { modele.lecture.chaine(c, dans: .toutes) } else { modele.rappels.basculer(d) } } fin: {
                    if p.debut > modele.maintenant { Image(systemName: modele.rappels.prevu(d) ? "bell.fill" : "bell").font(.system(size: 18, weight: .medium)).foregroundStyle(modele.rappels.prevu(d) ? .white : .white.opacity(0.42)).contentTransition(.symbolEffect(.replace)) }
                }
            }
        }
    }

    @ViewBuilder private func aRevoir(_ c: Chaine) -> some View {
        if let passes {
            if passes.isEmpty { Rien(icone: "clock.arrow.circlepath", titre: "Rien à revoir", detail: "Le fournisseur n’a rien gardé pour cette chaîne.").padding(.top, 40) }
            ForEach(jours(passes.map { ($0.programme, $0.adresse) }), id: \.jour) { j in
                titre(j.jour)
                ForEach(j.programmes, id: \.0.debut) { p, adresse in
                    LigneProgramme(p: p, enCours: false) { if let adresse { modele.lecture.lancer(modele.media(rejeu: p, adresse, sur: c)) } } fin: { Image(systemName: "play.circle").font(.system(size: 22)).foregroundStyle(Teinte.secondaire) }
                }
            }
        } else if echec { Rien(icone: "wifi.exclamationmark", titre: "Le serveur ne répond pas", detail: "Vérifie ta connexion, puis réessaie.").padding(.top, 40) } else { ProgressView().controlSize(.large).frame(maxWidth: .infinity).padding(.top, 60) }
    }

    private func titre(_ t: String) -> some View { Text(t).font(.velvo(21, .gras)).padding(.horizontal, marge).padding(.top, 22).padding(.bottom, 6).accessibilityAddTraits(.isHeader) }

    private func jours(_ l: [(Programme, String?)]) -> [(jour: String, programmes: [(Programme, String?)])] {
        var r: [(jour: String, programmes: [(Programme, String?)])] = []
        for x in l {
            let j = Temps.jour(x.0.debut, maintenant: modele.maintenant)
            if r.last?.jour == j { r[r.count - 1].programmes.append(x) } else { r.append((j, [x])) }
        }
        return r
    }
}

struct LigneProgramme<F: View>: View {
    let p: Programme
    let enCours: Bool
    let action: () -> Void
    @ViewBuilder let fin: () -> F
    @Environment(Modele.self) private var modele

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 14) {
                Text(Temps.heure(p.debut)).font(.velvo(16, .moyen)).monospacedDigit().foregroundStyle(enCours ? .white : Teinte.secondaire).frame(width: 66, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.titre).font(.velvo(17, .demi)).lineLimit(2).multilineTextAlignment(.leading)
                    if enCours { BarreAvancee(part: modele.maintenant.timeIntervalSince(p.debut) / max(1, p.duree), couleur: Teinte.rouge).frame(maxWidth: 200).padding(.vertical, 3) }
                    if let r = p.resume, !r.isEmpty { Text(r).font(.velvo(14)).foregroundStyle(Teinte.secondaire).lineLimit(2).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 0)
                fin().frame(width: 32).frame(minHeight: 24)
            }
            .padding(.horizontal, marge).padding(.vertical, 11).contentShape(.rect)
        }
        .buttonStyle(Appui())
    }
}

/// Les matchs du jour, puis la soirée de chaque chaîne.
struct CeSoir: View {
    @Environment(Modele.self) private var modele
    @State private var soir = Soiree()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !soir.matchs.isEmpty {
                    titre("Sport")
                    ForEach(soir.matchs) { LigneDiffuse(d: $0) }
                }
                if !soir.programmes.isEmpty {
                    titre("À la télé")
                    ForEach(soir.programmes) { LigneDiffuse(d: $0) }
                }
                if soir == Soiree() { Rien(icone: "moon.stars", titre: "Le guide arrive", detail: "Si rien ne s’affiche, ton fournisseur ne donne pas le programme de ces chaînes.").padding(.top, 120) }
            }
            .padding(.bottom, 30)
        }
        .background(Teinte.fond).navigationTitle("Ce soir").navigationBarTitleDisplayMode(.inline)
        .modifier(SuivreSoir(chaines: 40, sport: 40, soir: $soir))
    }
    private func titre(_ t: String) -> some View { Text(t).font(.velvo(24, .gras)).tracking(-0.4).padding(.horizontal, marge).padding(.top, 18).padding(.bottom, 6).accessibilityAddTraits(.isHeader) }
}

struct LigneDiffuse: View {
    let d: Diffuse
    @Environment(Modele.self) private var modele

    var body: some View {
        let prevu = modele.rappels.prevu(d), bientot = d.programme.debut > modele.maintenant
        HStack(spacing: 0) {
            Button { modele.lecture.chaine(d.chaine, dans: .toutes) } label: {
                HStack(spacing: 14) {
                    VignetteProgramme(d: d, largeur: 120, hauteur: 70)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(d.programme.titre).font(.velvo(17, .demi)).lineLimit(2).multilineTextAlignment(.leading)
                        Text("\(bientot ? Temps.heure(d.programme.debut) : "En ce moment"), \(d.chaine.nom)").font(.velvo(15)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(Appui())
            if bientot {
                Button { modele.rappels.basculer(d) } label: { Image(systemName: prevu ? "bell.fill" : "bell").font(.system(size: 18, weight: .medium)).foregroundStyle(prevu ? .white : .white.opacity(0.42)).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 60).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel(prevu ? "Ne plus me rappeler" : "Me rappeler").sensoryFeedback(.impact(weight: .light), trigger: prevu)
            }
        }
        .padding(.leading, marge).padding(.trailing, 8).padding(.vertical, 8)
    }
}

// MARK: - Sur l’iPhone

struct CarteTelechargement: View {
    let t: Telechargement
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation

    var body: some View {
        Button { if t.etat == .fini, let m = modele.telechargements.media(t.cle) { modele.lecture.lancer(m) } else { navigation.aller(.telechargements) } } label: {
            VStack(alignment: .leading, spacing: 8) {
                Affiche(adresse: t.affiche, titre: t.repere.titre, largeur: 124)
                    .overlay { if t.etat != .fini { Color.black.opacity(0.55); Text(t.etat == .cours ? "\(Int(t.progression * 100)) %" : t.etat == .echec ? "Arrêté" : t.etat == .pause ? "En pause" : "En attente").font(.velvo(17, .demi)).monospacedDigit() } }
                    .clipShape(.rect(cornerRadius: 12))
                if let s = t.repere.saison, let n = t.repere.numero { Text("S\(s) É\(n)").font(.velvo(14)).foregroundStyle(Teinte.secondaire) }
            }
        }
        .buttonStyle(Appui()).accessibilityLabel(t.repere.titre)
    }
}

struct PageTelechargements: View {
    @Environment(Modele.self) private var modele

    var body: some View {
        let l = modele.telechargements.file.liste
        Group {
            if l.isEmpty { Rien(icone: "arrow.down.to.line", titre: "Rien sur l’iPhone", detail: "Télécharge un film ou un épisode depuis sa fiche : il se regarde ensuite sans connexion.").frame(maxHeight: .infinity) } else {
                List {
                    Section { ForEach(l) { LigneTelechargement(t: $0) }.onDelete { i in for c in i.map({ l[$0].cle }) { modele.telechargements.file.retirer(c) } } } footer: {
                        Text("\(Temps.octets(l.reduce(0) { $0 + $1.recu })) utilisés, \(Temps.octets(modele.telechargements.magasin.libre())) libres").font(.velvo(14)).foregroundStyle(Teinte.secondaire)
                    }
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: marge, bottom: 8, trailing: 8)).listRowSeparator(.hidden).listSectionSeparator(.hidden)
                }
                .listStyle(.plain).scrollContentBackground(.hidden)
            }
        }
        .background(Teinte.fond).navigationTitle("Sur l’iPhone").navigationBarTitleDisplayMode(.inline)
    }
}

private struct LigneTelechargement: View {
    let t: Telechargement
    @Environment(Modele.self) private var modele

    var body: some View {
        let file = modele.telechargements.file
        HStack(spacing: 14) {
            Button { if let m = modele.telechargements.media(t.cle) { modele.lecture.lancer(m) } } label: {
                HStack(spacing: 14) {
                    Affiche(adresse: t.affiche, titre: t.repere.titre, largeur: 60, rayon: 9, taille: .vignette)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.repere.titre).font(.velvo(17, .demi)).lineLimit(2).multilineTextAlignment(.leading)
                        if let s = t.sousTitre { Text(s).font(.velvo(15)).foregroundStyle(Teinte.secondaire).lineLimit(1) }
                        if t.etat == .cours || t.etat == .pause { BarreAvancee(part: t.progression).frame(maxWidth: 180).padding(.vertical, 3) }
                        Text(detail).font(.velvo(14)).monospacedDigit().foregroundStyle(t.etat == .echec ? Teinte.rougeTexte : Teinte.secondaire).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(Appui()).disabled(t.etat != .fini)
            switch t.etat {
            case .cours, .attente: bouton("pause.fill", "Mettre en pause") { file.pause(t.cle) }
            case .pause: bouton("arrow.down", "Reprendre") { file.reprendre(t.cle) }
            case .echec: bouton("arrow.clockwise", "Réessayer") { file.reprendre(t.cle) }
            case .fini: bouton("trash", "Retirer") { withAnimation(.snappy) { file.retirer(t.cle) } }
            }
        }
    }

    private func bouton(_ icone: String, _ nom: String, _ faire: @escaping () -> Void) -> some View {
        Button(action: faire) { Image(systemName: icone).font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel(nom)
    }

    private var detail: String {
        switch t.etat {
        case .attente: "En attente"
        case .cours: t.total > 0 ? "\(Temps.octets(t.recu)) sur \(Temps.octets(t.total))" : Temps.octets(t.recu)
        case .pause: "En pause, \(Temps.octets(t.recu))"
        case .fini: Temps.octets(t.total)
        case .echec: t.erreur ?? Refus.coupe
        }
    }
}
