import AVKit
import SwiftUI
import VelvoCoeur

/// Choisir la télé : AirPlay pour une Apple TV, Chromecast pour les autres.
struct ChoixTele: View {
    let media: Media?
    @Environment(Modele.self) private var modele
    @Environment(\.dismiss) private var fermer

    var body: some View {
        let l = modele.lecture
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: "airplay.video").font(.system(size: 22)).frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("AirPlay").font(.velvo(18, .demi))
                            Text("Apple TV et télés compatibles").font(.velvo(15)).foregroundStyle(Teinte.secondaire)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Teinte.secondaire)
                    }
                    .frame(minHeight: 50).overlay { BoutonAirPlay() }
                } footer: {
                    if l.seance.essai?.moteur == .vlc { Text("AirPlay ne sait pas envoyer ce format. Utilise « Recopie de l’écran » dans le centre de contrôle.") } else if l.seance.media == nil { Text("Choisis ta télé, puis lance la lecture.") }
                }
                .listRowBackground(Color.white.opacity(0.07))
                Section("Chromecast") {
                    ForEach(l.lien.appareils) { a in
                        Button {
                            fermer()
                            l.versTele(a, media)
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "tv").font(.system(size: 21)).frame(width: 34)
                                Text(a.nom).font(.velvo(18, .demi))
                                Spacer()
                                if l.tele.appareil?.id == a.id { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)) }
                            }
                            .frame(minHeight: 50).contentShape(.rect)
                        }
                        .foregroundStyle(.white)
                    }
                    if LienGoogle.present {
                        HStack(spacing: 14) {
                            ProgressView().frame(width: 34)
                            Text(l.lien.appareils.isEmpty ? "Je cherche sur ton Wi-Fi" : "Je cherche encore").font(.velvo(17)).foregroundStyle(Teinte.secondaire)
                        }
                        .frame(minHeight: 50)
                    } else { Text("Indisponible dans cette version.").foregroundStyle(Teinte.secondaire) }
                    if let e = l.tele.echec { Text(e).foregroundStyle(Teinte.rougeTexte) }
                }
                .listRowBackground(Color.white.opacity(0.07))
            }
            .font(.velvo(17)).scrollContentBackground(.hidden)
            .navigationTitle("Sur la télé").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer", systemImage: "xmark") { fermer() } } }
        }
        .presentationDetents([.medium, .large]).preferredColorScheme(.dark)
        .onAppear { l.lien.chercher() }.onDisappear { l.lien.arreterRecherche() }
    }
}

/// Le choix d’AirPlay, invisible : il couvre toute la ligne.
private struct BoutonAirPlay: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        (v.prioritizesVideoDevices, v.tintColor, v.activeTintColor) = (true, .clear, .clear)
        v.accessibilityLabel = "AirPlay"
        return v
    }
    func updateUIView(_ v: AVRoutePickerView, context: Context) {
        // Son bouton est petit et centré : on l’étire sur toute la ligne.
        DispatchQueue.main.async { for b in v.subviews.compactMap({ $0 as? UIButton }) { b.frame = v.bounds } }
    }
}

/// Ce qui passe sur la télé, au-dessus des onglets.
struct BarreTele: ViewModifier {
    @Environment(Modele.self) private var modele

    func body(content: Content) -> some View {
        let oui = modele.lecture.tele.connexion != .aucune
        if #available(iOS 26.1, *) { content.tabViewBottomAccessory(isEnabled: oui) { barre } } else { content.overlay(alignment: .bottom) { if oui { barre.frame(height: 56).glassEffect(.regular, in: .capsule).padding(.horizontal, 20).padding(.bottom, 62) } } }
    }

    private var barre: some View {
        let l = modele.lecture, t = l.tele
        return HStack(spacing: 12) {
            Button { l.telecommande = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "tv").font(.system(size: 18, weight: .medium))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(t.media?.titre ?? t.appareil?.nom ?? "Télé").font(.velvo(16, .demi)).lineLimit(1)
                        Text(t.connexion == .enCours ? "Connexion" : t.media == nil ? "Prête" : "Sur \(t.appareil?.nom ?? "la télé")").font(.velvo(13)).foregroundStyle(Teinte.secondaire).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if t.media != nil { Button(t.joue ? "Pause" : "Lecture", systemImage: t.joue ? "pause.fill" : "play.fill") { t.basculer() }.labelStyle(.iconOnly).font(.system(size: 20)).frame(width: 44, height: 44) }
        }
        .padding(.horizontal, 18)
    }
}

/// L’iPhone devient la télécommande de la télé.
struct Telecommande: View {
    @Environment(Modele.self) private var modele
    @Environment(\.dismiss) private var fermer
    @State private var glisse: Double?
    @State private var volume: Double?

    var body: some View {
        let l = modele.lecture, t = l.tele
        VStack(spacing: 20) {
            HStack {
                BoutonRond(icone: "chevron.down", nom: "Fermer") { fermer() }
                Spacer()
                Label(t.appareil?.nom ?? "Télé", systemImage: "tv").font(.velvo(17, .demi))
                Spacer()
                reglages
            }
            Spacer(minLength: 0)
            if let m = t.media {
                image(m).shadow(color: .black.opacity(0.4), radius: 26, y: 16)
                VStack(spacing: 4) {
                    Text(m.titre).font(.velvo(25, .gras)).tracking(-0.5).multilineTextAlignment(.center).lineLimit(2)
                    if let s = m.sousTitre ?? modele.guide.enCours(l.chaineEnCours)?.titre { Text(s).font(.velvo(17)).foregroundStyle(Teinte.secondaire).lineLimit(1) }
                }
                if let p = t.panne { VStack(spacing: 4) { Text(p.titre).font(.velvo(17, .demi)); Text(p.detail).font(.velvo(15)).foregroundStyle(Teinte.secondaire) }.multilineTextAlignment(.center) }
                if !t.enDirect, t.panne == nil {
                    VStack(spacing: 0) {
                        Frise(position: t.position, duree: t.duree, glisse: $glisse) { t.aller($0) }
                        HStack { Text(Temps.minutage(glisse ?? t.position)); Spacer(); Text(t.duree > 0 ? Temps.minutage((glisse ?? t.position) - t.duree) : "") }.font(.velvo(14, .moyen)).monospacedDigit().foregroundStyle(Teinte.secondaire)
                    }
                }
                commandes
            } else {
                VStack(spacing: 14) {
                    if t.connexion == .enCours { ProgressView().controlSize(.large) } else { Image(systemName: "tv").font(.system(size: 60, weight: .light)) }
                    Text(t.connexion == .enCours ? "Connexion à \(t.appareil?.nom ?? "la télé")" : "La télé est prête").font(.velvo(22, .demi))
                    if t.connexion == .faite { Text("Choisis une chaîne, un film ou une série : il démarre là-bas.").font(.velvo(17)).foregroundStyle(Teinte.secondaire).multilineTextAlignment(.center) }
                }
            }
            Spacer(minLength: 0)
            if t.connexion == .faite {
                HStack(spacing: 14) {
                    Image(systemName: "speaker.fill")
                    Slider(value: Binding { volume ?? t.volume } set: { volume = $0; t.regler(volume: $0) }, in: 0...1) { if !$0 { volume = nil } }.accessibilityLabel("Volume de la télé")
                    Image(systemName: "speaker.wave.3.fill")
                }
                .font(.system(size: 15)).foregroundStyle(Teinte.secondaire)
            }
            HStack(spacing: 12) {
                if t.media != nil { Button("Sur l’iPhone") { l.quitterTele(continuer: true) }.buttonStyle(BoutonPlein()) }
                Button(t.media == nil ? "Déconnecter" : "Arrêter") { l.quitterTele(continuer: false) }.font(.velvo(18, .demi)).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 54).background(.white.opacity(0.14), in: .capsule)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 18).foregroundStyle(.white)
        .background { Teinte.fond.ignoresSafeArea() }.preferredColorScheme(.dark).presentationDragIndicator(.hidden)
        .onChange(of: t.connexion) { if t.connexion == .aucune { fermer() } }
    }

    @ViewBuilder private func image(_ m: Media) -> some View {
        switch m.genre {
        case .direct, .rejeu: TuileLogo(adresse: m.image, nom: m.titre, largeur: 300, hauteur: 180, rayon: 24)
        case .film: Affiche(adresse: m.image, titre: m.titre, largeur: 240, rayon: 20)
        case .episode: Fond(adresse: m.image, taille: .affiche, cote: 380).background(Teinte.de(m.titre)).frame(width: 330, height: 186).clipShape(.rect(cornerRadius: 22))
        }
    }

    private var commandes: some View {
        let l = modele.lecture, t = l.tele
        return HStack(spacing: 34) {
            if t.enDirect { cote("backward.end.fill", "Chaîne précédente") { l.zapper(-1) } } else { cote("gobackward.10", "Reculer de 10 secondes") { t.sauter(-10) } }
            Button { t.basculer() } label: {
                ZStack {
                    Circle().fill(.white)
                    if t.phase == .chargement { ProgressView().tint(Teinte.encre) } else { Image(systemName: t.phase == .panne ? "arrow.clockwise" : t.joue ? "pause.fill" : "play.fill").font(.system(size: 32, weight: .medium)).foregroundStyle(Teinte.encre).contentTransition(.symbolEffect(.replace)) }
                }
                .frame(width: 80, height: 80)
            }
            .buttonStyle(Appui()).accessibilityLabel(t.joue ? "Pause" : "Lecture")
            if t.enDirect { cote("forward.end.fill", "Chaîne suivante") { l.zapper(1) } } else { cote("goforward.10", "Avancer de 10 secondes") { t.sauter(10) } }
        }
    }
    private func cote(_ icone: String, _ nom: String, _ faire: @escaping () -> Void) -> some View { Button(action: faire) { Image(systemName: icone).font(.system(size: 28, weight: .medium)).frame(width: 60, height: 60).contentShape(.rect) }.buttonStyle(Appui()).accessibilityLabel(nom) }

    private var reglages: some View {
        let t = modele.lecture.tele
        return Menu {
            if t.audio.count > 1 { Picker("Langue", selection: Binding { t.audio.first(where: \.active)?.id ?? "" } set: { t.choisirAudio($0) }) { ForEach(t.audio) { Text($0.nom).tag($0.id) } }.pickerStyle(.menu) }
            if !t.sousTitres.isEmpty { Picker("Sous-titres", selection: Binding { t.sousTitres.first(where: \.active)?.id ?? "" } set: { t.choisirSousTitre($0.isEmpty ? nil : $0) }) { Text("Sans").tag(""); ForEach(t.sousTitres) { Text($0.nom).tag($0.id) } }.pickerStyle(.menu) }
            if t.media != nil, !t.enDirect { Picker("Vitesse", selection: Binding { t.vitesse } set: { t.choisirVitesse($0) }) { ForEach([0.5, 0.75, 1, 1.25, 1.5, 2], id: \.self) { Text($0 == 1 ? "Normale" : "\($0.formatted())×").tag($0) } }.pickerStyle(.menu) }
            if t.media?.suivant != nil { Button("Épisode suivant", systemImage: "forward.end") { t.passerAuSuivant() } }
        } label: { Image(systemName: "slider.horizontal.3").font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44).contentShape(.circle) }
            .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Réglages de la vidéo")
    }
}
