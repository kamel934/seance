import SwiftUI
import VelvoCoeur

struct Recherche: View {
    @Environment(Modele.self) private var modele
    @Environment(Navigation.self) private var navigation
    @State private var saisie = ""
    @State private var r: Trouve?
    @State private var toutes = false

    private nonisolated struct Trouve: Sendable {
        var pour: String
        var resultats = Resultats()
        var categories: [Categorie] = []
        var programmes: [Diffuse] = []
        var vide: Bool { resultats.vide && categories.isEmpty && programmes.isEmpty }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                if net.isEmpty { recentes } else if let r { if r.vide { rien(r.pour).padding(.top, 100) } else { resultats(r) } }
            }
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.immediately).background(Teinte.fond)
        .navigationTitle("Recherche").toolbarTitleDisplayMode(.inlineLarge)
        .searchable(text: $saisie, prompt: "Chaînes, films, séries, programmes")
        .onSubmit(of: .search) { modele.prefs.retenirRecherche(saisie) }
        .task(id: "\(net) \(modele.edition)") { await chercher() }
    }

    private var net: String { saisie.trimmingCharacters(in: .whitespaces) }

    private func chercher() async {
        toutes = false
        if net.isEmpty { return r = nil }
        try? await Task.sleep(for: .milliseconds(60))
        if Task.isCancelled { return }
        let (e, g, t, voulu, chercheur) = (modele.etalage, modele.guide.programmes, modele.maintenant, net, modele.chercheur)
        // Le pays de l’utilisateur passe devant les autres.
        let siennes = Genre.allCases.flatMap { modele.maisons[$0]?.categories ?? [] }, chez = Set(siennes.map(\.id))
        let x = await Task.detached(priority: .userInitiated) { () -> Trouve in
            var x = Trouve(pour: voulu)
            x.resultats = e.catalogue.chercher(voulu, limite: 200, chez: chez)
            x.categories = voulu.count < 2 ? [] : chercheur.chercher(voulu, dans: siennes + e.catalogue.categories.filter { !chez.contains($0.id) }, limite: 20)
            x.programmes = voulu.count < 3 ? [] : chercherProgrammes(g, e.catalogue.chaines, voulu, maintenant: t, limite: 20)
            return x
        }.value
        if !Task.isCancelled { r = x }
    }

    @ViewBuilder private func rien(_ pour: String) -> some View {
        let t = "Rien pour « \(pour) »"
        if modele.partiel {
            // Ce que l’on cherche se trouve peut-être dans un groupe que l’on ne garde pas.
            Rien(icone: "magnifyingglass", titre: t, detail: "Essaie un autre mot. Tu ne cherches que dans les groupes que tu gardes.", bouton: ("Choisir les groupes", { navigation.aller(.groupes(modele.genresAChoisir.first ?? .direct)) }))
        } else { Rien(icone: "magnifyingglass", titre: t, detail: "Essaie un autre mot, ou le début du titre.") }
    }

    @ViewBuilder private var recentes: some View {
        let l = modele.prefs.recherches
        if l.isEmpty { Rien(icone: "magnifyingglass", titre: "Que veux-tu regarder ?", detail: "Un titre, une chaîne, un pays, un match : tout se cherche ici.").padding(.top, 120) } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Dernières recherches").font(.velvo(22, .gras))
                    Spacer()
                    Button("Effacer") { withAnimation(.snappy) { modele.prefs.recherches = [] } }.font(.velvo(16)).foregroundStyle(Teinte.secondaire).frame(minHeight: 44)
                }
                ForEach(l, id: \.self) { t in
                    Button { saisie = t } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "clock").font(.system(size: 17)).foregroundStyle(Teinte.secondaire)
                            Text(t).font(.velvo(18))
                            Spacer()
                        }
                        .frame(minHeight: 50).contentShape(.rect)
                    }
                    .buttonStyle(Appui())
                }
            }
            .padding(.horizontal, marge)
        }
    }

    @ViewBuilder private func resultats(_ r: Trouve) -> some View {
        let x = r.resultats
        if !x.films.isEmpty { affiches("Films", x.films, .films) }
        if !x.series.isEmpty { affiches("Séries", x.series, .series) }
        if !x.chaines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                titre("Chaînes", x.chaines.count)
                ForEach(x.chaines.prefix(toutes ? 200 : 5)) { c in LigneChaine(c: c) { garder(); modele.lecture.chaine(c, dans: .toutes) }.frame(height: agrandi(52)).padding(.trailing, 8) }
                if x.chaines.count > 5, !toutes { Button("Voir les \(x.chaines.count) chaînes") { withAnimation(.snappy) { toutes = true } }.font(.velvo(16, .demi)).frame(minHeight: 44).padding(.horizontal, marge) }
            }
        }
        if !r.programmes.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                titre("À la télé", nil)
                ForEach(r.programmes) { LigneDiffuse(d: $0) }
            }
        }
        if !r.categories.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                titre("Catégories", nil)
                ForEach(r.categories) { k in
                    Button { garder(); navigation.ouvrir(k, en: modele.prefs.presentation(k.genre)) } label: {
                        HStack(spacing: 12) {
                            ImageCategorie(genre: k.genre, images: modele.etalage.images(k.id), nom: k.titre, largeur: 58, hauteur: 37, rayon: 8)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(k.titre).font(.velvo(16, .demi)).lineLimit(1)
                                Text([[k.prefixe, k.nomRayon.isEmpty ? nil : k.nomRayon].compactMap { $0 }.joined(separator: " "), k.genre.compter(k.nombre)].filter { !$0.isEmpty }.joined(separator: ", ")).font(.velvo(14)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, marge).padding(.vertical, 6).contentShape(.rect)
                    }
                    .buttonStyle(Appui())
                }
            }
        }
    }

    private func garder() { modele.prefs.retenirRecherche(saisie) }
    private func titre(_ t: String, _ n: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(t).font(.velvo(20, .gras)).tracking(-0.3)
            if let n, n > 1 { Text(n == 200 ? "200 et plus" : "\(n)").font(.velvo(15, .moyen)).foregroundStyle(Teinte.secondaire) }
        }
        .padding(.horizontal, marge).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
    private func affiches(_ t: String, _ l: [Oeuvre], _ g: Genre) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            titre(t, l.count)
            ScrollView(.horizontal) { LazyHStack(alignment: .top, spacing: 10) { ForEach(l) { o in CaseOeuvre(u: Une(genre: g, oeuvre: o), largeur: 100).simultaneousGesture(TapGesture().onEnded { garder() }) } }.padding(.horizontal, marge) }
                .scrollIndicators(.hidden).scrollClipDisabled()
        }
    }
}
