import SwiftUI
import VelvoCoeur

/// Debout, ce qui se trouve sous l’image : les chaînes voisines, les autres épisodes, ou le film et ses réglages.
struct SousImage: View {
    @Binding var panneau: Lecteur.Panneau?
    @Environment(Modele.self) private var modele
    /// Ce que l’on regardait, le temps que le lecteur se referme.
    @State private var dernier: Media?

    var body: some View {
        let l = modele.lecture, m = l.seance.media ?? dernier
        VStack(alignment: .leading, spacing: 0) {
            if panneau == .reglages, m?.genre == .direct || m?.genre == .episode {
                EnTeteVolet(titre: "Réglages de la vidéo", grand: true) { withAnimation(.snappy) { panneau = nil } }.padding(.top, 6)
                ScrollView { ReglagesVideo().padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24) }
            } else if let m {
                if let c = l.chaine(de: m) {
                    FicheChaine(c: c)
                    VoletChaines()
                } else { FicheVideo(m: m) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Teinte.fond)
        .onChange(of: l.seance.media, initial: true) { if let m = l.seance.media { dernier = m } }
    }
}

/// Le titre d’un volet, et de quoi le refermer.
private struct EnTeteVolet: View {
    let titre: String
    var nombre: Int?
    var grand = false
    var fermer: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(titre).font(.velvo(grand ? 22 : 19, .gras)).tracking(-0.3).lineLimit(1).accessibilityAddTraits(.isHeader)
            if let nombre { Text(Temps.nombre(nombre)).font(.velvo(15, .moyen)).foregroundStyle(Teinte.secondaire) }
            Spacer(minLength: 0)
            if let fermer { Button(action: fermer) { Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Fermer le volet") }
        }
        .foregroundStyle(.white).padding(.leading, 16).padding(.trailing, 6).frame(minHeight: fermer == nil ? 34 : 48)
    }
}

// MARK: - Direct

/// La chaîne que l’on regarde, ce qui y passe et ce qui suit.
private struct FicheChaine: View {
    let c: Chaine
    @Environment(Modele.self) private var modele

    var body: some View {
        let l = modele.guide.de(c), p = l.enCours(modele.maintenant), apres = l.suivant(modele.maintenant), favorite = modele.prefs.chainesFavorites.contains(c.id)
        HStack(alignment: .top, spacing: 12) {
            TuileLogo(adresse: c.logo, nom: c.nom, largeur: 74, hauteur: 47, rayon: 10)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(c.nom).font(.velvo(15, .moyen)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                    if c.en4K { Etiquette(texte: "4K") }
                }
                Text(p?.titre ?? "En direct").font(.velvo(18, .demi)).lineLimit(2)
                if let p {
                    HStack(spacing: 9) {
                        Text(Temps.heure(p.debut))
                        BarreAvancee(part: modele.maintenant.timeIntervalSince(p.debut) / max(1, p.duree), couleur: Teinte.rouge)
                        Text(Temps.heure(p.fin))
                    }
                    .font(.velvo(13)).monospacedDigit().foregroundStyle(Teinte.secondaire)
                }
                if let apres { Text("Ensuite, \(apres.titre)").font(.velvo(14)).foregroundStyle(Teinte.secondaire).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Marque(symbole: "heart", la: favorite, nom: favorite ? "Retirer de mes chaînes" : "Ajouter à mes chaînes") { modele.prefs.basculerFavorite(c.id) }.frame(height: 47)
        }
        .foregroundStyle(.white).padding(.leading, 16).padding(.trailing, 4).padding(.top, 14).padding(.bottom, 12)
    }
}

/// Les chaînes de la catégorie, sans quitter l’image.
struct VoletChaines: View {
    /// Debout, la liste reste sous l’image : rien à refermer.
    var fermer: (() -> Void)?
    @Environment(Modele.self) private var modele
    @State private var defilement = Defilement()

    var body: some View {
        let l = modele.lecture, ici = l.chaineEnCours?.id, chaines = modele.chaines(l.groupe), hauteur = agrandi(50)
        VStack(alignment: .leading, spacing: 0) {
            EnTeteVolet(titre: titre(l.groupe), nombre: chaines.count, fermer: fermer)
            GrandeListe(
                tranches: [Tranche(id: "chaines", lignes: chaines)], defilement: defilement, depart: ici.map { .voir($0) },
                hauteur: { _ in hauteur }, hauteurTitre: { _ in 0 }, repere: { $0.id },
                cellule: { c in LigneZapping(c: c).environment(modele) },
                titre: { _ in EmptyView() })
                .ignoresSafeArea(edges: .bottom)
        }
        .onChange(of: ici) { if let ici { defilement.voir(ligne: ici) } }
    }

    private func titre(_ g: Groupe) -> String {
        switch g {
        case .favoris: "Mes chaînes"
        case .toutes: "Toutes les chaînes"
        case let .categorie(id): modele.etalage.categorie(id)?.titre ?? "Chaînes"
        }
    }
}

private struct LigneZapping: View {
    let c: Chaine
    @Environment(Modele.self) private var modele

    var body: some View {
        let l = modele.lecture, ici = l.chaineEnCours?.id == c.id
        Button { l.chaine(c, dans: l.groupe) } label: {
            HStack(spacing: 11) {
                TuileLogo(adresse: c.logo, nom: c.nom, largeur: 54, hauteur: 35, rayon: 8)
                TexteChaine(c: c, serre: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white).padding(.horizontal, 10).frame(maxHeight: .infinity)
            .background(ici ? .white.opacity(0.16) : .clear, in: .rect(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 6).contentShape(.rect)
        }
        .buttonStyle(Appui()).accessibilityAddTraits(ici ? .isSelected : [])
    }
}

// MARK: - Films et séries

/// Ce que raconte la vidéo, puis les autres épisodes, ou les réglages d’un film.
private struct FicheVideo: View {
    let m: Media
    @Environment(Modele.self) private var modele
    @State private var toutLire = false
    @State private var saison: Int?

    private var oeuvre: Une? {
        guard let r = m.repere else { return nil }
        let g: Genre = r.genre == .film ? .films : .series
        return modele.etalage.oeuvre(g, r.id).map { Une(genre: g, oeuvre: $0) }
    }

    var body: some View {
        let u = oeuvre, f = u.flatMap { modele.fiches[$0.genre, $0.oeuvre] }
        let e = f?.episodes.first { $0.saison == m.repere?.saison && $0.numero == m.repere?.numero }
        VStack(alignment: .leading, spacing: 4) {
            Text(m.titre).font(.velvo(22, .gras)).tracking(-0.4).lineLimit(2).accessibilityAddTraits(.isHeader)
            if let t = m.sousTitre { Text(t).font(.velvo(16, .moyen)).foregroundStyle(Teinte.secondaire).lineLimit(2) } else if let u { infos(u.oeuvre, f) }
        }
        .foregroundStyle(.white).padding(.horizontal, marge).padding(.top, 14).padding(.bottom, 12)
        ScrollViewReader { lecteur in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let r = e?.resume ?? (m.genre == .film ? f?.fiche.resume ?? u?.oeuvre.resume : nil) {
                        Text(r).font(.velvo(15)).lineSpacing(3).foregroundStyle(.white.opacity(0.88)).lineLimit(toutLire ? nil : 4)
                            .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                            .onTapGesture { withAnimation(.snappy) { toutLire.toggle() } }
                            .accessibilityHint(toutLire ? "" : "Toucher pour tout lire").padding(.horizontal, marge)
                    }
                    if m.genre == .episode, let u, let f, !f.episodes.isEmpty {
                        ListeEpisodes(o: u.oeuvre, f: f, saison: $saison, enCours: e?.id)
                    } else { ReglagesVideo().padding(.horizontal, marge) }
                }
                .foregroundStyle(.white).padding(.bottom, 24)
            }
            // L’épisode que l’on regarde, même au milieu d’une longue saison.
            .onChange(of: e?.id, initial: true) {
                saison = e?.saison ?? saison
                if let e, let i = f?.episodes.filter({ $0.saison == e.saison }).firstIndex(where: { $0.id == e.id }), i > 2 { Task { lecteur.scrollTo(e.id, anchor: .center) } }
            }
        }
        .task(id: m.cle) { if let u { await modele.fiches.charger(u.genre, u.oeuvre) } }
    }

    private func infos(_ o: Oeuvre, _ f: FicheComplete?) -> some View {
        HStack(spacing: 9) {
            if let a = o.annee { Text(String(a)) }
            if let d = f?.fiche.duree { Text(Temps.duree(d)) }
            if let n = f?.fiche.note ?? o.note, n > 0 { Note(n: n) }
            ForEach(o.versions.etiquettes, id: \.self) { Etiquette(texte: $0) }
        }
        .font(.velvo(15, .moyen)).foregroundStyle(Teinte.secondaire)
    }
}

// MARK: - Réglages

/// Les réglages, couché, au bord de l’image.
struct VoletReglages: View {
    var body: some View { ScrollView { ReglagesVideo().padding(20) } }
}

/// Image, langue, sous-titres, vitesse, version et lecteur.
struct ReglagesVideo: View {
    @Environment(Modele.self) private var modele

    var body: some View {
        let s = modele.lecture.seance
        VStack(alignment: .leading, spacing: 18) {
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
                        let n = versions.nommer(v, source: modele.nomSource)
                        ligne(n.nom, v.signature == actuelle, n.detail) {
                            if let m = s.media { modele.prefs.versions[m.repere.map { $0.genre == .film ? $0.cle : "serie:\($0.id)" } ?? m.cle] = v.signature }
                            s.changerVersion(v)
                        }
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
    }

    private func groupe<C: View>(_ titre: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(titre).font(.velvo(18, .gras)).padding(.bottom, 2).accessibilityAddTraits(.isHeader)
            c()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func ligne(_ nom: String, _ active: Bool, _ detail: String? = nil, _ faire: @escaping () -> Void) -> some View {
        Button(action: faire) { LigneChoix((nom, detail ?? ""), active) }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }
}
