import SwiftUI
import UIKit
import VelvoCoeur

/// Langue, sous-titres, image, format, version, vitesse : un bouton chacun, qui dit ce qui est mis et ouvre un petit menu. Là où il n’y a rien à choisir, pas de bouton.
struct BoutonsVideo: View, Equatable {
    /// Des tuiles sous l’image ; couché, des capsules posées dessus.
    let debout: Bool
    /// Celle de ce qui est écrit au-dessus des tuiles.
    var bord: CGFloat = 16
    @Environment(Modele.self) private var modele

    /// Les commandes se redessinent plusieurs fois par seconde, avec la position du film ; ces boutons, seulement quand ils changent.
    nonisolated static func == (a: Self, b: Self) -> Bool { a.debout == b.debout }

    var body: some View {
        let l = [langue, sousTitres, image, format, version, vitesse]
        if l.contains(where: { $0 != nil }) {
            Group {
                if debout { rangee(l).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, bord).padding(.bottom, 12) } else {
                    // Sur un petit iPhone, tous n’y tiennent pas toujours.
                    ViewThatFits(in: .horizontal) {
                        rangee(l)
                        ScrollView(.horizontal) { rangee(l) }.scrollIndicators(.hidden)
                    }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
    }

    /// Un par un, sans `ForEach` : pendant que les commandes apparaissent, SwiftUI mesure cette rangée depuis un autre fil que le principal. Y composer une liste arrêtait l’appli.
    private func rangee(_ l: [Choix?]) -> some View { GlassEffectContainer(spacing: 8) { HStack(spacing: 8) { bouton(l[0]); bouton(l[1]); bouton(l[2]); bouton(l[3]); bouton(l[4]); bouton(l[5]) } } }
    @ViewBuilder private func bouton(_ c: Choix?) -> some View { if let c { BoutonMenu(c: c, debout: debout) } }

    // MARK: Ce que l’on peut choisir

    private var seance: Seance { modele.lecture.seance }

    private var langue: Choix? {
        let s = seance
        guard s.audio.count > 1 else { return nil }
        return Choix(nom: "Langue", valeur: court(s.audio.first(where: \.active)) ?? "Auto") { [modele] in
            let l = modele.lecture, voulue = modele.prefs.langues.audio
            let defaut = [ligne("Celle de la vidéo", voulue == nil) { l.vouloir(audio: nil) }] + proposees(s.audio, voulue).map { x in ligne(x.nom, x.code == voulue) { l.vouloir(audio: x.code) } }
            return [
                groupe(s.audio.map { p in ligne(p.nom, p.active) { s.choisirAudio(p.id) } }),
                UIMenu(title: "Langue par défaut", subtitle: voulue.flatMap { nomLangue($0) } ?? "Celle de la vidéo", children: defaut),
            ]
        }
    }

    private var sousTitres: Choix? {
        let s = seance
        guard !s.sousTitres.isEmpty else { return nil }
        return Choix(nom: "Sous-titres", valeur: court(s.sousTitres.first(where: \.active)) ?? "Sans") { [modele] in
            let l = modele.lecture, voulus = modele.prefs.langues.textes ?? .siBesoin
            let langue: String? = if case let .langue(c) = voulus { c } else { nil }
            let defaut = [
                ligne("Si besoin", voulus == .siBesoin, "Quand la voix est dans une autre langue") { l.vouloir(textes: .siBesoin) },
                ligne("Sans", voulus == .sans) { l.vouloir(textes: .sans) },
            ] + proposees(s.sousTitres, langue).map { x in ligne(x.nom, x.code == langue) { l.vouloir(textes: .langue(x.code)) } }
            return [
                groupe([ligne("Sans", !s.sousTitres.contains(where: \.active)) { s.choisirSousTitre(nil) }] + s.sousTitres.map { p in ligne(p.nom, p.active) { s.choisirSousTitre(p.id) } }),
                UIMenu(title: "Sous-titres par défaut", subtitle: langue.flatMap { nomLangue($0) } ?? (voulus == .sans ? "Sans" : "Si besoin"), children: defaut),
            ]
        }
    }

    private var image: Choix? {
        let s = seance
        guard !s.images.isEmpty || s.lecteurs.count > 1 else { return nil }
        return Choix(nom: "Image", valeur: (s.imageMax ?? s.image).map(nomDefinition) ?? "Auto") {
            var l: [UIMenuElement] = []
            if !s.images.isEmpty { l.append(groupe([ligne("Automatique", s.imageMax == nil, s.image.map(nomDefinition)) { s.choisirImage(nil) }] + s.images.map { t in ligne(nomDefinition(t), s.imageMax == t) { s.choisirImage(t) } })) }
            if s.lecteurs.count > 1 {
                l.append(groupe([
                    ligne("iPhone", s.essai?.moteur == .apple, "Conseillé") { s.choisirLecteur(.apple) },
                    ligne("VLC", s.essai?.moteur == .vlc, "Si le son ou l’image manque") { s.choisirLecteur(.vlc) },
                ], "Lecteur"))
            }
            return l
        }
    }

    private var format: Choix? {
        let l = modele.lecture
        // Par AirPlay, c’est la télé qui pose l’image.
        guard l.seance.media != nil, !l.seance.surTele else { return nil }
        return Choix(nom: "Format", valeur: l.format.nom) {
            [
                groupe([ligne(.entiere, l), ligne(.remplir, l, "Sans bandes noires, bords coupés"), ligne(.etirer, l, "Sans bandes noires, image déformée")]),
                groupe([ligne(.large, l, "Si les visages sont trop fins"), ligne(.carre, l, "Si les visages sont trop larges")]),
            ]
        }
    }

    private var version: Choix? {
        let s = seance, versions = (s.media?.versions ?? []).distinctes
        guard versions.count > 1 else { return nil }
        let ici = versions.first { $0.signature == s.essai?.version?.signature }
        return Choix(nom: "Version", valeur: ici.map { versions.nommer($0, source: modele.nomSource).nom } ?? "Auto") { [modele] in
            versions.map { v in
                let n = versions.nommer(v, source: modele.nomSource)
                return ligne(n.nom, v.signature == ici?.signature, n.detail) {
                    if let m = s.media { modele.prefs.versions[m.cleOeuvre] = v.signature }
                    s.changerVersion(v)
                }
            }
        }
    }

    private var vitesse: Choix? {
        let s = seance
        guard s.media != nil, !s.enDirect else { return nil }
        return Choix(nom: "Vitesse", valeur: nommer(s.vitesse)) { [0.5, 0.75, 1, 1.25, 1.5, 2].map { v in ligne(nommer(v), s.vitesse == v) { s.choisirVitesse(v) } } }
    }
}

/// « Français, VFF Atmos » : le premier mot suffit sur un bouton.
private func court(_ p: Piste?) -> String? { p.map { $0.nom.split(separator: ",").first.map(String.init) ?? $0.nom } }
private func nommer(_ vitesse: Double) -> String { vitesse == 1 ? "Normale" : "\(vitesse.formatted(.number.locale(Locale(identifier: "fr_FR"))))×" }
/// Les langues que cette vidéo propose, et celle que l’on veut déjà : toutes les autres sont dans les réglages.
private func proposees(_ l: [Piste], _ voulue: String?) -> [(code: String, nom: String)] { languesProposees.filter { x in x.code == voulue || l.contains { dansLaLangue($0.langue, x.code) } } }

private func ligne(_ titre: String, _ mise: Bool, _ detail: String? = nil, _ faire: @escaping () -> Void) -> UIMenuElement {
    UIAction(title: titre, subtitle: detail?.isEmpty == true ? nil : detail, state: mise ? .on : .off) { _ in faire() }
}
private func ligne(_ f: Format, _ l: Lecture, _ detail: String? = nil) -> UIMenuElement { ligne(f.nom, l.format == f, detail) { withAnimation(.smooth(duration: 0.3)) { l.format = f } } }
private func groupe(_ l: [UIMenuElement], _ titre: String = "") -> UIMenuElement { UIMenu(title: titre, options: .displayInline, children: l) }

private struct Choix {
    let nom: String, valeur: String
    /// Composé au moment où il s’ouvre.
    let menu: () -> [UIMenuElement]
}

// MARK: - Le bouton et son menu

private struct BoutonMenu: View {
    let c: Choix, debout: Bool
    @Environment(Modele.self) private var modele
    @State private var enfonce = false

    var body: some View {
        Group {
            if debout {
                VStack(spacing: 1) {
                    Text(c.nom).font(.velvo(13)).foregroundStyle(Teinte.secondaire)
                    Text(c.valeur).font(.velvo(15, .demi))
                }
                .minimumScaleFactor(0.75).padding(.horizontal, 3).frame(maxWidth: 130).frame(height: 50)
                .glassEffect(.regular.tint(.white.opacity(0.08)), in: .rect(cornerRadius: 14, style: .continuous))
            } else {
                HStack(spacing: 6) {
                    Text(c.nom).font(.velvo(15)).foregroundStyle(.white.opacity(0.75))
                    Text(c.valeur).font(.velvo(15, .demi))
                }
                .padding(.horizontal, 14).frame(height: 44).fixedSize().glassEffect(.surImage, in: .capsule)
            }
        }
        .foregroundStyle(.white).lineLimit(1).accessibilityHidden(true)
        .opacity(enfonce ? 0.6 : 1).scaleEffect(enfonce ? 0.96 : 1).animation(.snappy(duration: 0.2), value: enfonce)
        .overlay {
            ZoneMenu(nom: c.nom, valeur: c.valeur, elements: c.menu, enfoncer: { enfonce = $0 }) { oui in
                // D’un bouton à l’autre, le second s’ouvre parfois avant que le premier soit refermé.
                if oui { modele.lecture.menu = c.nom } else if modele.lecture.menu == c.nom { modele.lecture.menu = nil }
            }
        }
    }
}

/// Le menu d’iOS, posé sur un bouton. Celui de SwiftUI ne dit pas quand il s’ouvre : les commandes s’effaceraient, et lui avec.
private struct ZoneMenu: UIViewRepresentable {
    let nom: String, valeur: String
    let elements: () -> [UIMenuElement]
    let enfoncer: (Bool) -> Void
    let ouvrir: (Bool) -> Void

    func makeUIView(context _: Context) -> Zone {
        let z = Zone(type: .custom)
        z.showsMenuAsPrimaryAction = true
        // La première ligne reste en haut, même quand il s’ouvre vers le haut.
        z.preferredMenuElementOrder = .fixed
        z.menu = UIMenu()
        return z
    }
    func updateUIView(_ z: Zone, context _: Context) {
        (z.elements, z.enfoncer, z.ouvrir) = (elements, enfoncer, ouvrir)
        (z.accessibilityLabel, z.accessibilityValue) = (nom, valeur)
    }
    func sizeThatFits(_ p: ProposedViewSize, uiView _: Zone, context _: Context) -> CGSize? { p.replacingUnspecifiedDimensions() }
    static func dismantleUIView(_ z: Zone, coordinator _: ()) { if z.ouvert { z.ouvrir(false) } }

    final class Zone: UIButton {
        var elements: () -> [UIMenuElement] = { [] }
        var enfoncer: (Bool) -> Void = { _ in }
        var ouvrir: (Bool) -> Void = { _ in }
        private(set) var ouvert = false

        override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { enfoncer(isHighlighted) } } }

        /// Entier avant de s’ouvrir : composé plus tard, il apparaîtrait vide un instant.
        override func contextMenuInteraction(_ i: UIContextMenuInteraction, configurationForMenuAtLocation p: CGPoint) -> UIContextMenuConfiguration? {
            menu = UIMenu(children: elements())
            return super.contextMenuInteraction(i, configurationForMenuAtLocation: p)
        }
        override func contextMenuInteraction(_ i: UIContextMenuInteraction, willDisplayMenuFor c: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
            super.contextMenuInteraction(i, willDisplayMenuFor: c, animator: animator)
            ouvert = true
            ouvrir(true)
        }
        override func contextMenuInteraction(_ i: UIContextMenuInteraction, willEndFor c: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
            super.contextMenuInteraction(i, willEndFor: c, animator: animator)
            ouvert = false
            ouvrir(false)
        }
    }
}
