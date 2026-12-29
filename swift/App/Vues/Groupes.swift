import SwiftUI
import VelvoCoeur

/// Les groupes du fournisseur, « EU », « AR », « VIP » : toucher ceux que l’on garde fait disparaître les autres de toute l’appli.
struct ChoixGroupes: View {
    @State var genre: Genre
    @Environment(Modele.self) private var modele

    var body: some View {
        let l = modele.prefixes[genre] ?? [], gardes = modele.gardes(genre), genres = modele.genresAChoisir
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if genres.count > 1 {
                    Picker("Genre", selection: $genre) { ForEach(genres, id: \.self) { Text($0.nom).tag($0) } }.pickerStyle(.segmented).padding(.horizontal, marge)
                }
                Text(phrase(l, gardes)).font(.velvo(17)).foregroundStyle(gardes.isEmpty ? Teinte.secondaire : .white)
                    .frame(maxWidth: .infinity, minHeight: agrandi(46), alignment: .leading).padding(.horizontal, marge)
                LazyVStack(spacing: 0) {
                    ForEach(l) { p in
                        LigneGroupe(p: p, genre: genre, garde: gardes.contains(p.id), masque: !gardes.isEmpty && !gardes.contains(p.id)) { withAnimation(.snappy) { modele.basculer(p, genre) } }
                    }
                }
                .id(genre)
                .padding(.vertical, 6).background(Teinte.bloc, in: .rect(cornerRadius: 20, style: .continuous)).padding(.horizontal, 12)
                Text("Tes favoris et ce que tu as commencé restent, même s’ils viennent d’un groupe masqué.")
                    .font(.velvo(15)).foregroundStyle(Teinte.secondaire).padding(.horizontal, marge)
            }
            .padding(.top, 12).padding(.bottom, 30)
        }
        .background(Teinte.fond)
        .navigationTitle("Groupes affichés").navigationBarTitleDisplayMode(.inline)
        .toolbar { if !gardes.isEmpty { ToolbarItem(placement: .topBarTrailing) { Button("Tout afficher") { withAnimation(.snappy) { modele.toutMontrer(genre) } } } } }
        .sensoryFeedback(.selection, trigger: gardes)
    }

    private func phrase(_ l: [Prefixe], _ gardes: Set<String>) -> String {
        if gardes.isEmpty { return "Touche les groupes à garder. Les autres disparaîtront de toute l’appli." }
        let noms = l.filter { gardes.contains($0.id) }.map(\.nom)
        if noms.count > 6 { return "Tu gardes \(noms.count) groupes sur \(l.count). Les autres sont masqués." }
        let liste = noms.count > 1 ? noms.dropLast().joined(separator: ", ") + " et " + noms[noms.count - 1] : noms.joined()
        return "Tu gardes \(liste). Le reste est masqué."
    }
}

/// Un groupe, avec de quoi savoir ce qu’il contient.
private struct LigneGroupe: View {
    let p: Prefixe, genre: Genre, garde: Bool, masque: Bool
    let basculer: () -> Void

    var body: some View {
        Button(action: basculer) {
            HStack(spacing: 12) {
                ImageCategorie(genre: genre, images: p.images, nom: p.nom, largeur: genre == .direct ? 58 : 80, hauteur: 38, rayon: 9)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(p.nom).font(.velvo(17, .demi))
                        Text(genre.compter(p.nombre)).font(.velvo(14)).foregroundStyle(Teinte.secondaire)
                    }
                    .lineLimit(1)
                    Text(p.exemples.joined(separator: ", ")).font(.velvo(14)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: garde ? "checkmark.circle.fill" : "circle").font(.system(size: 22, weight: garde ? .medium : .light))
                    .symbolRenderingMode(.palette).foregroundStyle(garde ? Teinte.encre : .white.opacity(0.42), .white).frame(width: 28)
            }
            .padding(.leading, 14).padding(.trailing, 14).frame(height: agrandi(56)).contentShape(.rect).opacity(masque ? 0.45 : 1)
        }
        .buttonStyle(Appui())
        .accessibilityLabel("\(p.nom), \(genre.compter(p.nombre))").accessibilityAddTraits(garde ? .isSelected : [])
    }
}
