import AVFoundation
import MediaPlayer
import SwiftUI

/// Le son et la luminosité, réglés sur l’image : le doigt monte ou descend, à droite ou à gauche.
@Observable final class SonEtLumiere {
    enum Genre { case son, lumiere }
    /// Ce que l’on règle en ce moment.
    private(set) var genre: Genre?
    /// De 0 à 1.
    private(set) var niveau = 0.0
    /// Le doigt est posé : reste à savoir s’il bouge. Gardée jusqu’à ce qu’il se lève, même s’il a déjà bougé.
    @ObservationIgnored private var attente: Task<Void, Never>?
    /// Il a bougé assez pour que l’on sache ce qu’il veut : on ne se repose plus la question.
    @ObservationIgnored private var juge = false
    /// Le niveau d’avant le geste.
    @ObservationIgnored private var avant = 0.0
    @ObservationIgnored private var hauteur: CGFloat = 0
    /// Ce que le doigt parcourt d’un bout à l’autre.
    @ObservationIgnored private var course: CGFloat = 260
    @ObservationIgnored private lazy var volume = Volume()

    private var scene: UIWindowScene? { UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first }

    /// Ce que le doigt parcourt avant que l’on sache où il va.
    private static let seuil: CGFloat = 12

    /// Où en est le doigt depuis qu’il s’est posé, et ce qu’il réglerait. `descendre` : vers le bas aussi, il règle sans que l’on ait d’abord à rester appuyé. `prendre` dit s’il a le droit de régler.
    func suivre(_ d: CGSize, _ g: Genre, course c: CGFloat, descendre: Bool, _ prendre: @escaping () -> Bool) {
        defer { hauteur = -d.height }
        if genre != nil { return changer(par: -d.height - hauteur) }
        if juge { return }
        if attente == nil {
            course = c
            attente = Task {
                // Par petits pas : quand l’appli vient de se figer un instant, le doigt a peut-être déjà bougé, et elle a le temps de l’apprendre.
                for pas in 1...6 {
                    try? await Task.sleep(for: .milliseconds(40))
                    if Task.isCancelled { return }
                    // Un toucher ordinaire ne prépare rien.
                    if pas == 3, g == .son { volume.preparer(scene?.keyWindow) }
                }
                if prendre() { commencer(g) }
            }
        }
        let loin = hypot(d.width, d.height)
        if loin > 4, g == .son { volume.preparer(scene?.keyWindow) }
        if loin <= Self.seuil { return }
        attente?.cancel()
        juge = true
        guard abs(d.height) > abs(d.width), descendre || d.height < 0, prendre() else { return }
        commencer(g)
        changer(par: d.height < 0 ? max(0, -d.height - Self.seuil) : min(0, Self.seuil - d.height))
    }

    private func commencer(_ g: Genre) {
        niveau = g == .son ? volume.niveau : Double(scene?.screen.brightness ?? 0.5)
        avant = niveau
        withAnimation(.easeOut(duration: 0.15)) { genre = g }
    }

    /// Un second doigt s’est posé : c’était un zoom. Vrai si l’on réglait déjà ; le niveau d’avant revient alors.
    func ceder() -> Bool {
        if attente == nil { return false }
        attente?.cancel()
        juge = true
        guard genre != nil else { return false }
        changer(par: CGFloat(avant - niveau) * course)
        withAnimation(.easeIn(duration: 0.2)) { genre = nil }
        return true
    }

    /// Quand l’appli a pris du retard, le dernier mouvement n’arrive qu’avec le doigt qui se lève.
    func finir(_ d: CGSize) { if genre != nil { changer(par: -d.height - hauteur) } }

    /// Le doigt s’est levé, ou iOS a pris le geste. Vrai s’il réglait.
    func lever() -> Bool {
        attente?.cancel()
        (attente, juge) = (nil, false)
        volume.ranger()
        if genre == nil { return false }
        withAnimation(.easeIn(duration: 0.2)) { genre = nil }
        return true
    }

    /// Arrivé au bout, revenir en arrière compte tout de suite.
    private func changer(par y: CGFloat) {
        let n = min(1, max(0, niveau + Double(y / course)))
        if n == niveau { return }
        niveau = n
        // iOS remet de lui-même la luminosité des réglages dès que l’on verrouille l’iPhone.
        if genre == .son { volume.mettre(n) } else { scene?.screen.brightness = n }
    }
}

/// Le volume de l’iPhone. Le curseur d’Apple est la seule façon de le changer : il reste caché, et seulement le temps du geste, car sa présence empêche aussi iOS de montrer sa jauge quand on se sert des boutons.
private final class Volume {
    private lazy var vue: MPVolumeView = {
        let v = MPVolumeView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        v.alpha = 0.01
        v.isUserInteractionEnabled = false
        v.accessibilityElementsHidden = true
        // Son bouton de verre se devinerait.
        v.setVolumeThumbImage(UIImage(), for: .normal)
        return v
    }()
    private var posee: Date?
    private var retrait: Task<Void, Never>?
    private var curseur: UISlider? { posee != nil ? vue.subviews.lazy.compactMap { $0 as? UISlider }.first : nil }

    /// Un peu avant de s’en servir : posé dans l’écran, il lui faut un instant pour prendre le volume du moment.
    func preparer(_ f: UIWindow?) {
        retrait?.cancel()
        guard posee == nil, let f else { return }
        f.insertSubview(vue, at: 0)
        posee = Date()
    }
    /// Au retour d’une autre appli, iOS donne parfois un ancien volume : le curseur, lui, est à jour, un instant après avoir été posé.
    var niveau: Double {
        if let posee, posee.timeIntervalSinceNow < -0.1, let v = curseur?.value, v > 0 { return Double(v) }
        return Double(AVAudioSession.sharedInstance().outputVolume)
    }
    /// Le changer ne suffit pas toujours : on lui dit aussi qu’il a bougé, comme sous un doigt.
    func mettre(_ v: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { [weak self] in
            guard let c = self?.curseur else { return }
            c.setValue(Float(v), animated: false)
            c.sendActions(for: .valueChanged)
        }
    }
    /// Retiré trop tôt, le dernier réglage ferait apparaître la jauge d’iOS.
    func ranger() {
        guard posee != nil else { return }
        retrait?.cancel()
        retrait = Task {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
            vue.removeFromSuperview()
            posee = nil
        }
    }
}

/// Où en est ce que l’on règle.
struct Jauge: View {
    let niveaux: SonEtLumiere, genre: SonEtLumiere.Genre
    var body: some View {
        let n = niveaux.niveau, son = genre == .son
        HStack(spacing: 13) {
            Image(systemName: son ? (n > 0 ? "speaker.wave.3.fill" : "speaker.slash.fill") : "sun.max.fill", variableValue: son ? n : 1).font(.system(size: 19, weight: .medium)).frame(width: 28)
            Capsule().fill(.white.opacity(0.28)).overlay(alignment: .leading) { Rectangle().fill(.white).frame(width: 140 * n) }.clipShape(.capsule).frame(width: 140, height: 7)
        }
        .foregroundStyle(.white).padding(.horizontal, 18).frame(height: 46).glassEffect(.surImage, in: .capsule)
        .accessibilityElement().accessibilityLabel(son ? "Son" : "Luminosité").accessibilityValue("\(Int((n * 100).rounded())) %").accessibilityIdentifier("jauge")
        // Au bout, le doigt le sent.
        .sensoryFeedback(.impact(weight: .light), trigger: n == 0 || n == 1) { $1 }
    }
}
