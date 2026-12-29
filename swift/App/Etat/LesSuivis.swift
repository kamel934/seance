import Foundation
import UserNotifications
import VelvoCoeur

/// Surveille les séries de Ma liste et celles que l’on regarde, pour annoncer leurs nouveaux épisodes.
@Observable final class LesSuivis {
    @ObservationIgnored private unowned let modele: Modele
    @ObservationIgnored private var tour: Task<Void, Never>?

    init(_ m: Modele) { modele = m }

    /// Une demande par série : on se limite aux plus récentes.
    private var suivies: [Oeuvre] { seriesSuivies(maListe: modele.prefs.maListe, modele.prefs.avancements).prefix(40).compactMap { modele.etalage.oeuvre(.series, $0) } }

    /// Séries suivies qui ont des épisodes jamais ouverts, les dernières arrivées d’abord.
    var nouveautes: [(serie: Oeuvre, episodes: [(saison: Int, numero: Int)])] {
        let p = modele.prefs
        func depuis(_ s: Oeuvre) -> Date { p.suivis[s.id]?.depuis ?? .distantPast }
        let l = suivies.compactMap { s -> (serie: Oeuvre, episodes: [(saison: Int, numero: Int)])? in
            let e = p.suivis[s.id]?.inedits(serie: s.id, p.avancements, maintenant: modele.maintenant) ?? []
            return e.isEmpty ? nil : (s, e)
        }
        return l.sorted { depuis($0.serie) > depuis($1.serie) }
    }

    /// Épisodes jamais ouverts d’une série suivie, « saison:numéro ».
    func inedits(_ id: String) -> Set<String> {
        Set((modele.prefs.suivis[id]?.inedits(serie: id, modele.prefs.avancements, maintenant: modele.maintenant) ?? []).map { "\($0.saison):\($0.numero)" })
    }

    func relire() {
        tour?.cancel()
        tour = Task {
            // Laisse l’accueil s’afficher d’abord.
            try? await Task.sleep(for: .seconds(1.5))
            for s in suivies {
                if Task.isCancelled { return }
                // Certains fournisseurs ne datent pas leurs ajouts : on regarde alors de temps en temps.
                if let a = modele.prefs.suivis[s.id], a.ajout == s.ajout, Date().timeIntervalSince(a.lu) < 12 * 3600 { continue }
                let f = await modele.fiches.charger(.series, s)
                if Task.isCancelled { return }
                if f.panne || f.episodes.isEmpty { continue }
                modele.prefs.suivis[s.id] = Suivi.comparer(modele.prefs.suivis[s.id], f.episodes, ajout: s.ajout, maintenant: Date())
            }
        }
    }
}

/// Prévient deux minutes avant un programme.
@Observable final class LesRappels: NSObject, UNUserNotificationCenterDelegate {
    @ObservationIgnored private unowned let modele: Modele
    /// L’iPhone refuse les notifications : à dire à l’utilisateur.
    var refuse = false

    init(_ m: Modele) {
        modele = m
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    static func cle(_ d: Diffuse) -> String { "\(d.chaine.id)@\(Int(d.programme.debut.timeIntervalSince1970))" }
    func prevu(_ d: Diffuse) -> Bool { modele.prefs.rappels.contains(Self.cle(d)) }

    func basculer(_ d: Diffuse) {
        let cle = Self.cle(d), centre = UNUserNotificationCenter.current()
        if modele.prefs.rappels.remove(cle) != nil { return centre.removePendingNotificationRequests(withIdentifiers: [cle]) }
        Task {
            guard (try? await centre.requestAuthorization(options: [.alert, .sound])) == true else { return refuse = true }
            let c = UNMutableNotificationContent()
            (c.title, c.body, c.sound, c.userInfo) = (d.programme.titre, "À \(Temps.heure(d.programme.debut)) sur \(d.chaine.nom)", .default, ["chaine": d.chaine.id])
            let dans = max(5, d.programme.debut.timeIntervalSinceNow - 120)
            try? await centre.add(UNNotificationRequest(identifier: cle, content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: dans, repeats: false)))
            modele.prefs.rappels.insert(cle)
        }
    }

    /// Les rappels passés ne servent plus.
    func ranger() {
        let encore = modele.prefs.rappels.filter { c in c.lastIndex(of: "@").flatMap { Double(c[c.index(after: $0)...]) }.map { $0 > Date().timeIntervalSince1970 } ?? false }
        if encore != modele.prefs.rappels { modele.prefs.rappels = encore }
    }

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, willPresent _: UNNotification, withCompletionHandler fini: @escaping (UNNotificationPresentationOptions) -> Void) { fini([.banner, .list, .sound]) }

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler fini: @escaping () -> Void) {
        if let id = r.notification.request.content.userInfo["chaine"] as? String { Task { @MainActor in await self.ouvrirChaine(id) } }
        fini()
    }

    private func ouvrirChaine(_ id: String) async {
        // Au lancement, le catalogue n’est pas encore relu.
        for _ in 0..<40 where !modele.ouvert { try? await Task.sleep(for: .milliseconds(250)) }
        if let c = modele.etalage.chaine(id) { modele.lecture.chaine(c, dans: .toutes) }
    }
}
