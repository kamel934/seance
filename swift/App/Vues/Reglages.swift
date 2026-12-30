import SwiftUI
import VelvoCoeur

struct Reglages: View {
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation
    @State private var ajout = false
    @State private var ouverte: Source?

    var body: some View {
        @Bindable var prefs = modele.prefs
        List {
            Section("Sources") {
                ForEach(modele.sources) { s in Button { ouverte = s } label: { LigneSource(s: s) }.foregroundStyle(.white) }
                Button { ajout = true } label: { Label("Ajouter une source", systemImage: "plus") }.frame(minHeight: 44)
                if modele.sources.count > 1 {
                    Picker("Afficher", selection: $prefs.source) {
                        Text("Toutes").tag(String?.none)
                        ForEach(modele.sources) { Text($0.nom).tag(String?.some($0.id)) }
                    }
                    .onChange(of: prefs.source) { modele.refaire() }
                }
            }
            .listRowBackground(fond)
            Section {
                ForEach(Genre.allCases, id: \.self) { g in
                    let regions = modele.etalage.regions(g)
                    if regions.rayons.count > 1 {
                        LabeledContent(g.nom) {
                            Menu {
                                ForEach(regions) { r in
                                    if r.rayons.count == 1 { Button(r.nom) { modele.habiter(g, r.rayons[0]) } } else { Menu(r.nom) { ForEach(r.rayons) { x in Button(x.nom) { modele.habiter(g, x) } } } }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(modele.maisons[g].map(nomRayon) ?? "Choisir").foregroundStyle(Teinte.secondaire)
                                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Teinte.secondaire)
                                }
                            }
                        }
                    }
                }
            } header: { Text("Ouvrir en premier") } footer: { Text("Le pays déjà déplié en haut de chaque liste.") }
            .listRowBackground(fond)
            Section {
                Button { navigation.aller(.presentation) } label: {
                    LabeledContent("Présentation") { HStack(spacing: 8) { Text(presentation); Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)) } }
                }
                .foregroundStyle(.white)
            } header: { Text("Affichage") }
            .listRowBackground(fond)
            Section {
                Picker("Langue", selection: $prefs.langues.audio) {
                    Text("Celle de la vidéo").tag(String?.none)
                    ForEach(languesProposees, id: \.code) { Text($0.nom).tag(String?.some($0.code)) }
                }
                Picker("Sous-titres", selection: Binding { modele.prefs.langues.textes ?? .siBesoin } set: { modele.prefs.langues.textes = $0 }) {
                    Text("Si besoin").tag(Langues.Textes.siBesoin)
                    Text("Sans").tag(Langues.Textes.sans)
                    ForEach(languesProposees, id: \.code) { Text($0.nom).tag(Langues.Textes.langue($0.code)) }
                }
            } header: { Text("Langue par défaut") } footer: { Text("Mise d’office sur toutes les vidéos qui l’ont. « Si besoin » : des sous-titres seulement quand la voix est dans une autre langue.") }
            .listRowBackground(fond)
            // Celle qui continue en bas de l’écran les prend aussitôt.
            .onChange(of: prefs.langues) { modele.lecture.seance.revoirLangues() }
            Section {
                Toggle("Toujours ouvrir en paysage", isOn: $prefs.enPaysage).tint(.green)
                Toggle("Lecture en arrière-plan", isOn: $prefs.arrierePlan).tint(.green)
            } header: { Text("Lecture") } footer: { Text("Sans l’ouverture en paysage, une vidéo s’ouvre comme tu tiens l’iPhone. En arrière-plan, le son continue quand tu quittes Velvo ou que l’écran est éteint.") }
            .listRowBackground(fond)
            Section {
                if let g = modele.genresAChoisir.first {
                    Button { navigation.aller(.groupes(g)) } label: {
                        LabeledContent("Groupes affichés") { HStack(spacing: 8) { Text(modele.partiel ? "Une partie" : "Tous"); Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)) } }
                    }
                    .foregroundStyle(.white)
                }
                Button { navigation.aller(.masquees) } label: {
                    LabeledContent("Catégories masquées") { HStack(spacing: 8) { Text("\(modele.masquees.count)"); Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)) } }
                }
                .foregroundStyle(.white)
            } header: { Text("Contenu") }
            .listRowBackground(fond)
            CleTmdb().listRowBackground(fond)
            Section {
                Button { navigation.aller(.telechargements) } label: { LabeledContent("Téléchargements") { HStack(spacing: 8) { Text("\(modele.telechargements.file.liste.count)"); Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)) } } }.foregroundStyle(.white)
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
            }
            .listRowBackground(fond)
        }
        .font(.velvo(17)).scrollContentBackground(.hidden).background(Teinte.fond)
        .navigationTitle("Réglages").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $ajout) { AjoutSource() }
        .sheet(item: $ouverte) { FicheSource(id: $0.id) }
    }

    private var fond: Color { .white.opacity(0.07) }
    /// La même partout, ou une par onglet.
    private var presentation: String {
        let l = Set(Genre.allCases.map { modele.prefs.presentation($0) })
        return l.count == 1 ? l.first?.nom ?? "" : "Selon l’onglet"
    }
    private func nomRayon(_ r: RayonVu) -> String { [r.rayon.nom.isEmpty ? nil : r.rayon.prefixe, r.nom].compactMap { $0 }.joined(separator: " ") }
}

private struct LigneSource: View {
    let s: Source
    @Environment(Modele.self) private var modele

    var body: some View {
        let etat = modele.suivi[s.id]
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(s.nom).font(.velvo(18, .demi))
                Text(etat?.erreur ?? (etat?.charge == true ? "Actualisation" : s.fin.map { "Jusqu’au \(Temps.date($0))" } ?? "Connectée")).font(.velvo(15)).foregroundStyle(etat?.erreur == nil ? Teinte.secondaire : Teinte.rougeTexte).multilineTextAlignment(.leading)
            }
            Spacer()
            if etat?.charge == true { ProgressView() } else { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Teinte.secondaire) }
        }
        .padding(.vertical, 5).contentShape(.rect)
    }
}

/// Une source : son contenu, son abonnement, et de quoi la renommer ou la retirer.
private struct FicheSource: View {
    let id: String
    @Environment(Modele.self) private var modele
    @Environment(\.dismiss) private var fermer
    @State private var nom = ""
    @State private var retirer = false

    var body: some View {
        NavigationStack {
            if let s = modele.sources.first(where: { $0.id == id }) {
                let c = modele.parSource[id], etat = modele.suivi[id]
                List {
                    Section {
                        LabeledContent("Nom") { TextField("Nom", text: $nom).multilineTextAlignment(.trailing).submitLabel(.done).onSubmit { modele.renommer(id, nom) } }
                        LabeledContent("Adresse", value: adresse(s.acces))
                        if let f = s.fin { LabeledContent("Abonnement", value: "jusqu’au \(Temps.date(f))") }
                        if let n = s.connexions { LabeledContent("Écrans en même temps", value: "\(n)") }
                    }
                    if let c {
                        Section {
                            LabeledContent("Chaînes", value: Temps.nombre(c.chaines.count))
                            LabeledContent("Films", value: Temps.nombre(c.films.count))
                            LabeledContent("Séries", value: Temps.nombre(c.series.count))
                            LabeledContent("Mise à jour", value: "\(Temps.jour(c.date)) à \(Temps.heure(c.date))")
                        }
                    }
                    Section {
                        Button { modele.actualiser(s) } label: { HStack { Label("Actualiser", systemImage: "arrow.clockwise"); Spacer(); if etat?.charge == true { ProgressView() } } }.disabled(etat?.charge == true)
                        Button("Retirer cette source", systemImage: "trash", role: .destructive) { retirer = true }.foregroundStyle(Teinte.rougeTexte)
                    } footer: { if let e = etat?.erreur { Text(e).foregroundStyle(Teinte.rougeTexte) } }
                }
                .font(.velvo(17)).navigationTitle(s.nom).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Terminé") { modele.renommer(id, nom); fermer() } } }
                .confirmationDialog("Retirer « \(s.nom) » ?", isPresented: $retirer, titleVisibility: .visible) {
                    Button("Retirer", role: .destructive) { fermer(); modele.retirer(id) }
                } message: { Text("Ses chaînes, ses films et ses séries disparaîtront de Velvo.") }
                .onAppear { nom = s.nom }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func adresse(_ a: Acces) -> String {
        switch a {
        case let .xtream(s, _, _): URL(string: s)?.host() ?? s
        case let .m3u(l, _): URL(string: l)?.host() ?? "Liste M3U"
        case let .fichier(_, nom, _): nom
        }
    }
}

/// Ajouter une source sans repasser par le rideau.
private struct AjoutSource: View {
    @Environment(Modele.self) private var modele
    @Environment(\.dismiss) private var fermer
    @State private var erreur: String?
    @State private var essai = 0
    @State private var depart: Acces?
    @State private var enCours = false

    var body: some View {
        FormulaireSource(depart: depart, erreur: erreur) { a in
            enCours = true
            Task {
                do {
                    let s = try await modele.ajouter(a)
                    modele.actualiser(s)
                    fermer()
                } catch {
                    (depart, erreur, enCours) = (a, error.localizedDescription, false)
                    essai += 1
                }
            }
        }
        .id(essai).disabled(enCours).overlay { if enCours { ProgressView().controlSize(.large) } }
    }
}

/// Les fiches de TMDB, avec la clé de l’utilisateur.
private struct CleTmdb: View {
    @Environment(Modele.self) private var modele
    @State private var saisie = ""
    @State private var message: String?
    @State private var enCours = false

    var body: some View {
        Section {
            if modele.fiches.cleTmdb == nil {
                TextField("Clé TMDB", text: $saisie).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done).onSubmit(valider)
                Button { valider() } label: { HStack { Text("Relier TMDB"); Spacer(); if enCours { ProgressView() } } }.disabled(saisie.trimmingCharacters(in: .whitespaces).isEmpty || enCours)
            } else {
                Label("TMDB est relié", systemImage: "checkmark.circle.fill")
                Button("Retirer la clé", role: .destructive) { modele.fiches.cleTmdb = nil }.foregroundStyle(Teinte.rougeTexte)
            }
        } header: { Text("Fiches TMDB") } footer: { Text(message ?? "Grandes images, acteurs, sagas et résumés en français. La clé est gratuite sur themoviedb.org, dans Paramètres puis API.").foregroundStyle(message == nil ? Color.secondary : Teinte.rougeTexte) }
    }

    private func valider() {
        let cle = saisie.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleTmdbValable(cle) else { return message = "Ce n’est pas une clé TMDB : elle fait 32 signes." }
        enCours = true
        Task {
            defer { enCours = false }
            do {
                if try await Tmdb(cle: cle).verifier() { (modele.fiches.cleTmdb, message, saisie) = (cle, nil, "") } else { message = "TMDB ne reconnaît pas cette clé." }
            } catch { message = "TMDB ne répond pas. Vérifie ta connexion, puis réessaie." }
        }
    }
}

struct CategoriesMasquees: View {
    @Environment(Modele.self) private var modele

    var body: some View {
        let l = modele.masquees
        Group {
            if l.isEmpty { Rien(icone: "eye", titre: "Tout est visible", detail: "Reste appuyé sur une catégorie pour la masquer.").frame(maxHeight: .infinity) } else {
                List(l) { k in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text([k.prefixe, k.nomRayon.isEmpty ? nil : k.nomRayon, k.court].compactMap { $0 }.joined(separator: " ")).font(.velvo(17, .demi))
                            Text(k.genre.nom).font(.velvo(15)).foregroundStyle(Teinte.secondaire)
                        }
                        Spacer()
                        Button("Montrer") {
                            withAnimation(.snappy) { modele.prefs.masquer(k.id) }
                            modele.refaire()
                        }
                        .font(.velvo(16, .demi)).buttonStyle(.bordered)
                    }
                    .listRowBackground(Color.white.opacity(0.07))
                }
                .scrollContentBackground(.hidden)
            }
        }
        .background(Teinte.fond).navigationTitle("Catégories masquées").navigationBarTitleDisplayMode(.inline)
    }
}
