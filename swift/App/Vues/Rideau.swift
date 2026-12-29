import SwiftUI

/// Un rideau de velours qui ondule, suit le doigt et s’écarte en V.
struct Rideau: View {
    var ouvert: Bool
    var eclat: Bool
    @State private var depart = Date()
    @State private var scene = Scene()
    @Environment(\.accessibilityReduceMotion) private var calme
    @Environment(\.scenePhase) private var phase

    /// Durée de l’ouverture, en secondes.
    static let ouverture = 1.25

    /// Ce qui bouge d’une image à l’autre, sans redessiner l’appli.
    private final class Scene {
        var avant: Date?
        var ouverture = 0.0, eclat = 0.0
        var doigt = CGPoint(x: 0.5, y: 0.7), presence = 0.0
        var voulu: CGPoint?

        func avancer(_ t: Date, ouvert: Bool, eclat e: Bool) {
            let dt = min(max(t.timeIntervalSince(avant ?? t), 0), 0.05)
            avant = t
            func vers(_ de: Double, _ a: Double, _ vitesse: Double) -> Double { de + (a - de) * (1 - exp(-dt * vitesse)) }
            ouverture = max(0, min(1, ouverture + (ouvert ? dt : -dt) / Rideau.ouverture))
            eclat = vers(eclat, e ? 1 : 0, 4)
            presence = vers(presence, voulu == nil ? 0 : 1, voulu == nil ? 2.5 : 7)
            if let voulu { doigt = CGPoint(x: vers(doigt.x, voulu.x, 9), y: vers(doigt.y, voulu.y, 9)) }
        }
    }

    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(paused: phase == .background || (calme && !ouvert))) { t in
                let _ = scene.avancer(t.date, ouvert: ouvert && !calme, eclat: eclat)
                let o = scene.ouverture
                Rectangle().colorEffect(ShaderLibrary.velours(
                    .float2(g.size),
                    .float(calme ? 2 : t.date.timeIntervalSince(depart) + 2),
                    .float(o * o * (3 - 2 * o)),
                    .float3(scene.doigt.x, scene.doigt.y, scene.presence),
                    .float(scene.eclat)))
            }
            .opacity(calme && ouvert ? 0 : 1).animation(.easeOut(duration: 0.4), value: ouvert)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { if !calme { scene.voulu = CGPoint(x: $0.location.x / g.size.width, y: 1 - $0.location.y / g.size.height) } }
                .onEnded { _ in scene.voulu = nil })
        }
        .ignoresSafeArea().accessibilityHidden(true)
    }
}

/// Un pan du V, dans un carré de 1024.
private nonisolated struct Pan: Shape {
    let points: [CGPoint]
    func path(in r: CGRect) -> Path {
        Path { p in
            p.addLines(points.map { CGPoint(x: r.minX + ($0.x - 170) / 684 * r.width, y: r.minY + ($0.y - 214) / 598 * r.height) })
            p.closeSubpath()
        }
    }
}

/// Le V du logo : ses deux pans de satin se rejoignent à l’arrivée.
struct GrandV: View {
    var taille: CGFloat
    @State private var gauche = 0.0
    @State private var droite = 0.0
    @Environment(\.accessibilityReduceMotion) private var calme

    private static let pan1 = Pan(points: [(192, 236), (362, 236), (586, 790), (438, 790)].map { CGPoint(x: $0.0, y: $0.1) })
    private static let pan2 = Pan(points: [(662, 236), (832, 236), (586, 790), (438, 790)].map { CGPoint(x: $0.0, y: $0.1) })

    private func satin(_ pan: Pan, _ couleurs: [Color], _ milieu: Double, _ de: UnitPoint, _ a: UnitPoint) -> some View {
        let degrade = LinearGradient(stops: [.init(color: couleurs[0], location: 0), .init(color: couleurs[1], location: milieu), .init(color: couleurs[2], location: 1)], startPoint: de, endPoint: a)
        return pan.fill(degrade).overlay(pan.stroke(degrade, style: StrokeStyle(lineWidth: taille * 0.05, lineJoin: .round)))
    }

    var body: some View {
        ZStack {
            satin(Self.pan1, [Color(red: 1, green: 0.6, blue: 0.66), Color(red: 0.94, green: 0.28, blue: 0.42), Color(red: 0.49, green: 0.04, blue: 0.2)], 0.35, .init(x: 0.09, y: 0), .init(x: 0.54, y: 1))
                .offset(x: (gauche - 1) * taille * 0.42, y: (gauche - 1) * taille * 0.95).opacity(min(1, gauche * 1.6))
            satin(Self.pan2, [Color(red: 1, green: 0.89, blue: 0.84), Color(red: 1, green: 0.5, blue: 0.545), Color(red: 0.83, green: 0.12, blue: 0.33)], 0.4, .init(x: 0.95, y: 0), .init(x: 0.44, y: 1))
                .compositingGroup().shadow(color: .black.opacity(0.45), radius: taille * 0.05, x: -taille * 0.03, y: taille * 0.02)
                .offset(x: (1 - droite) * taille * 0.42, y: (droite - 1) * taille * 0.95).opacity(min(1, droite * 1.6))
        }
        .frame(width: taille, height: taille * 0.88)
        .onAppear {
            withAnimation(calme ? nil : .spring(duration: 0.9, bounce: 0.2).delay(0.25)) { gauche = 1 }
            withAnimation(calme ? nil : .spring(duration: 0.9, bounce: 0.2).delay(0.43)) { droite = 1 }
        }
        .accessibilityHidden(true)
    }
}
