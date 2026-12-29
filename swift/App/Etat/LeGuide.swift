import Foundation
import VelvoCoeur

/// Le guide TV : demandé chaîne par chaîne quand on la voit, ou d’un bloc pour une liste M3U.
@Observable final class LeGuide {
    /// Programmes par chaîne ; une liste vide veut dire « pas de guide ».
    private(set) var programmes: GuideTV = [:]
    @ObservationIgnored private unowned let modele: Modele
    @ObservationIgnored private var lues: [String: Date] = [:]
    @ObservationIgnored private var file: [Chaine] = []
    @ObservationIgnored private var actives = 0

    init(_ m: Modele) { modele = m }

    func de(_ c: Chaine?) -> [Programme] { c.flatMap { programmes[$0.id] } ?? [] }
    func enCours(_ c: Chaine?) -> Programme? { de(c).enCours(modele.maintenant) }

    func demander(_ l: [Chaine]) { for c in l.reversed() { demander(c) } }

    /// Demande le guide de cette chaîne ; les dernières demandées passent d’abord.
    func demander(_ c: Chaine) {
        guard c.epg != nil, c.versions.contains(where: { $0.flux != nil }), Date().timeIntervalSince(lues[c.id] ?? .distantPast) > 3 * 3600 else { return }
        lues[c.id] = Date()
        file.append(c)
        // Un défilement rapide laisse derrière lui des chaînes que l’on ne voit plus.
        while file.count > 90 { lues[file.removeFirst().id] = nil }
        avancer()
    }

    private func avancer() {
        while actives < 4, let c = file.popLast() {
            actives += 1
            Task {
                await lire(c)
                actives -= 1
                avancer()
            }
        }
    }

    private func client(_ v: Version) -> ClientXtream? { modele.sources.first { $0.id == v.source }.flatMap { ClientXtream($0.acces) } }

    private func lire(_ c: Chaine) async {
        for v in c.versions {
            guard let flux = v.flux, let client = client(v) else { continue }
            do { programmes[c.id] = try await client.guideCourt(flux) } catch { lues[c.id] = Date().addingTimeInterval(-3 * 3600 + 300) }
            return // les autres copies de la chaîne partagent le même guide
        }
    }

    /// Programmes passés que le fournisseur garde encore, les plus récents d’abord.
    func aRevoir(_ c: Chaine) async throws -> [(programme: Programme, adresse: String)] {
        for v in c.versions {
            guard let flux = v.flux, let client = client(v), let source = modele.sources.first(where: { $0.id == v.source }) else { continue }
            let passes = try await client.guideComplet(flux).filter { $0.rejeu != nil && $0.fin < Date() }
            if !passes.isEmpty { return passes.reversed().compactMap { p in adresseRejeu(source, flux: flux, p).map { (p, $0) } } }
        }
        return []
    }

    private nonisolated struct Garde: Codable, Sendable { var date: Date; var guide: GuideTV }

    /// Un catalogue vient d’arriver : le gros guide des listes M3U suit, gardé sur l’iPhone.
    func suivreCatalogue() {
        for s in modele.sources {
            guard ClientXtream(s.acces) == nil, let c = modele.parSource[s.id], !c.guides.isEmpty, Date().timeIntervalSince(lues[s.id] ?? .distantPast) > 1800 else { continue }
            lues[s.id] = Date()
            let nom = "guide-\(s.id).json"
            Task {
                if let g = await Task.detached(operation: { Fichiers.lire(nom, Garde.self) }).value {
                    programmes.merge(g.guide) { $1 }
                    if Date().timeIntervalSince(g.date) < 6 * 3600 { return }
                }
                let t = Date()
                guard let g = try? await chargerGuide(c.guides, chaines: c.chaines, fenetre: t.addingTimeInterval(-3 * 3600)...t.addingTimeInterval(30 * 3600)), !g.isEmpty else { return }
                programmes.merge(g) { $1 }
                Task.detached { Fichiers.ecrire(nom, Garde(date: t, guide: g)) }
            }
        }
    }
}
