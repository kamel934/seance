import SwiftUI
import VelvoCoeur

/// Les matchs du jour, et le grand programme de chaque chaîne.
nonisolated struct Soiree: Sendable, Equatable {
    var matchs: [Diffuse] = []
    var programmes: [Diffuse] = []
    init() {}
    init(_ chaines: [Chaine], _ guide: GuideTV, sport: Set<String>, _ t: Date) {
        matchs = matchsDuJour(chaines, guide, sport: { sport.contains($0.id) }, maintenant: t)
        let deja = Set(matchs.map(\.id))
        programmes = ceSoir(chaines, guide, maintenant: t).filter { !deja.contains($0.id) }
    }
}

extension Modele {
    /// Les favorites d’abord, puis les premières chaînes du pays, puis celles de sport.
    func chainesDuSoir(_ combien: Int, sport: Int) -> (chaines: [Chaine], sport: Set<String>) {
        let e = etalage
        let duPays = maisons[.direct].map(e.chaines) ?? []
        func deSport(_ c: Chaine) -> Bool { estChaineDeSport(c, c.categories.compactMap { e.categorie($0)?.nom }) }
        var vues: Set<String> = [], sportives: Set<String> = [], l: [Chaine] = []
        for c in prefs.chainesFavorites.compactMap(e.chaine) + duPays where c.epg != nil && !c.adulte && l.count < combien && vues.insert(c.id).inserted {
            l.append(c)
            if deSport(c) { sportives.insert(c.id) }
        }
        var n = 0
        for c in duPays where c.epg != nil && !c.adulte && n < sport && !vues.contains(c.id) && deSport(c) {
            vues.insert(c.id)
            sportives.insert(c.id)
            l.append(c)
            n += 1
        }
        return (l, sportives)
    }
}

/// Demande les guides qu’il faut, et refait la soirée à mesure qu’ils arrivent.
struct SuivreSoir: ViewModifier {
    let chaines: Int, sport: Int
    @Binding var soir: Soiree
    @Environment(Modele.self) private var modele
    @State private var choix: (chaines: [Chaine], sport: Set<String>) = ([], [])

    private struct Quand: Equatable { var guides: Int, minute: Int, chaines: Int }

    func body(content: Content) -> some View {
        content
            .task(id: "\(modele.etalage.catalogue.date)\(modele.maisons[.direct]?.id ?? "")\(modele.prefs.chainesFavorites.count)") {
                choix = modele.chainesDuSoir(chaines, sport: sport)
                modele.guide.demander(choix.chaines)
            }
            .task(id: Quand(guides: modele.guide.programmes.count, minute: Int(modele.maintenant.timeIntervalSince1970 / 60), chaines: choix.chaines.count)) {
                // Les guides arrivent par dizaines : on attend une accalmie.
                try? await Task.sleep(for: .milliseconds(350))
                if Task.isCancelled || choix.chaines.isEmpty { return }
                let (l, s, g, t) = (choix.chaines, choix.sport, modele.guide.programmes, modele.maintenant)
                let r = await Task.detached(priority: .userInitiated) { Soiree(l, g, sport: s, t) }.value
                if !Task.isCancelled, r != soir { withAnimation(.smooth) { soir = r } }
            }
    }
}
