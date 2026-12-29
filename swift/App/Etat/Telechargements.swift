import Foundation
import UIKit
import VelvoCoeur

/// Films et épisodes gardés sur l’iPhone.
@Observable final class Telechargements {
    @ObservationIgnored private unowned let modele: Modele
    @ObservationIgnored let magasin = MagasinFichiers()
    @ObservationIgnored private(set) lazy var file: FileTelechargements = creerFile()

    init(_ m: Modele) { modele = m }

    private func creerFile() -> FileTelechargements {
        let nom = "telechargements.json"
        return FileTelechargements(Fichiers.lire(nom, [Telechargement].self) ?? [], .init(
            magasin: magasin,
            candidats: { [unowned self] t in
                let versions = await modele.media(cle: t.cle)?.versions ?? [t.version]
                return candidats(t.repere.genre == .film ? .film : .episode, versions, voulue: t.version, modele.sources)
            },
            sonder: { await sonderFichier($0) },
            ecrire: { Fichiers.ecrire(nom, $0) }))
    }

    /// De quoi lire un titre gardé quand le catalogue ne le connaît plus.
    func media(_ cle: String) -> Media? {
        guard let t = file.trouver(cle), t.etat == .fini else { return nil }
        let a = modele.prefs.avancements[cle]
        return mediaGarde(t, parmi: file.liste, depart: a.map { $0.vu ? 0 : $0.position } ?? 0)
    }

    func garder(_ m: Media, affiche: String?) { if let v = m.choisie ?? m.versions.first { file.ajouter(m, v, affiche: affiche) } }
    /// Un même bouton : télécharger, mettre en pause, reprendre.
    func basculer(_ m: Media, affiche: String?) {
        switch file.trouver(m.cle)?.etat {
        case nil: garder(m, affiche: affiche)
        case .cours, .attente: file.pause(m.cle)
        case .pause, .echec: file.reprendre(m.cle)
        case .fini: break
        }
    }
    /// Pour lire « sur l’iPhone » d’abord : les titres prêts, les plus récents en premier.
    var prets: [Telechargement] { file.liste.filter { $0.etat == .fini }.sorted { $0.date > $1.date } }
}

private nonisolated func sonderFichier(_ c: Candidat) async -> Reponse {
    guard let u = URL(string: c.adresse) else { return Reponse(code: 0) }
    var r = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
    for (n, v) in c.entetes { r.setValue(v, forHTTPHeaderField: n) }
    r.setValue("bytes=0-1", forHTTPHeaderField: "Range")
    guard let (flux, reponse) = try? await URLSession.shared.bytes(for: r), let h = reponse as? HTTPURLResponse else { return Reponse(code: 0) }
    flux.task.cancel()
    let entiere = h.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap { Int64($0) }
    return Reponse(code: h.statusCode, type: h.mimeType, taille: entiere ?? (h.statusCode == 200 && h.expectedContentLength > 0 ? h.expectedContentLength : nil))
}

/// Les fichiers, téléchargés par le système : ils continuent d’arriver quand l’appli est fermée.
final class MagasinFichiers: NSObject, Magasin, URLSessionDownloadDelegate {
    private struct Attente { var suite: CheckedContinuation<Bool, any Error>, avancer: (Int64, Int64) -> Void, dernier = Date.distantPast }
    private var attentes: [String: Attente] = [:]
    /// Transferts retrouvés au lancement, commencés quand l’appli était encore ouverte.
    private var retrouves: [String: URLSessionDownloadTask] = [:]
    private var recherche: Task<Void, Never>?
    /// À appeler quand le système a réveillé l’appli pour un téléchargement fini.
    static var reveil: (() -> Void)?

    nonisolated static let dossier: URL = {
        var d = URL.documentsDirectory.appending(path: "films", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? d.setResourceValues(v)
        // La première version de Velvo rangeait ses films ailleurs. Celle-ci ne sait pas les lire : elle rend la place.
        try? FileManager.default.removeItem(at: .documentsDirectory.appending(path: "telechargements"))
        return d
    }()
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: "app.velvo.tv.films")
        (c.isDiscretionary, c.sessionSendsLaunchEvents, c.httpMaximumConnectionsPerHost) = (false, true, 1)
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()

    override init() {
        super.init()
        recherche = Task {
            for t in await session.allTasks { if let d = t as? URLSessionDownloadTask, let f = d.taskDescription { retrouves[f] = d } }
        }
    }

    func adresse(_ f: String) -> URL { Self.dossier.appending(path: f) }
    private func reprise(_ f: String) -> URL { Self.dossier.appending(path: f + ".reprise") }

    func lancer(_ f: String, _ c: Candidat, avancer: @escaping (Int64, Int64) -> Void) async throws -> Bool {
        await recherche?.value
        guard let u = URL(string: c.adresse) else { throw URLError(.badURL) }
        let t: URLSessionDownloadTask
        if let deja = retrouves.removeValue(forKey: f), deja.state == .running || deja.state == .suspended { t = deja }
        else if let d = try? Data(contentsOf: reprise(f)) {
            t = session.downloadTask(withResumeData: d)
            try? FileManager.default.removeItem(at: reprise(f))
        } else {
            var r = URLRequest(url: u)
            for (n, v) in c.entetes { r.setValue(v, forHTTPHeaderField: n) }
            t = session.downloadTask(with: r)
        }
        t.taskDescription = f
        return try await withCheckedThrowingContinuation { s in
            attentes[f] = Attente(suite: s, avancer: avancer)
            t.resume()
        }
    }

    func pause(_ f: String) { arreter(f, garder: true) }
    func effacer(_ f: String) {
        arreter(f, garder: false)
        for u in [adresse(f), reprise(f)] { try? FileManager.default.removeItem(at: u) }
    }
    private func arreter(_ f: String, garder: Bool) {
        let a = attentes.removeValue(forKey: f), r = reprise(f)
        Task {
            for t in await session.allTasks where t.taskDescription == f {
                if garder, let d = t as? URLSessionDownloadTask { if let suite = await d.cancelByProducingResumeData() { try? suite.write(to: r) } } else { t.cancel() }
            }
            a?.suite.resume(returning: false)
        }
    }
    func taille(_ f: String) -> Int64 { ((try? FileManager.default.attributesOfItem(atPath: adresse(f).path(percentEncoded: false))) ?? [:])[.size] as? Int64 ?? 0 }
    func libre() -> Int64 { (try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max }

    // MARK: Ce que dit le système

    nonisolated func urlSession(_: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo u: URL) {
        guard let f = t.taskDescription else { return }
        let code = (t.response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { return }
        let a = Self.dossier.appending(path: f)
        try? FileManager.default.removeItem(at: a)
        try? FileManager.default.moveItem(at: u, to: a)
    }
    nonisolated func urlSession(_: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten n: Int64, totalBytesExpectedToWrite total: Int64) {
        guard let f = t.taskDescription else { return }
        MainActor.assumeIsolated {
            guard let a = attentes[f], Date().timeIntervalSince(a.dernier) > 0.8 else { return }
            attentes[f]?.dernier = Date()
            a.avancer(n, max(0, total))
        }
    }
    nonisolated func urlSession(_: URLSession, task t: URLSessionTask, didCompleteWithError e: (any Error)?) {
        guard let f = t.taskDescription else { return }
        let code = (t.response as? HTTPURLResponse)?.statusCode ?? 0
        let suite = (e as? URLError)?.downloadTaskResumeData
        MainActor.assumeIsolated {
            if let suite { try? suite.write(to: reprise(f)) }
            guard let a = attentes.removeValue(forKey: f) else { return }
            if let e { a.suite.resume(throwing: e) } else if (200..<300).contains(code) { a.suite.resume(returning: true) } else { a.suite.resume(throwing: URLError(.badServerResponse)) }
        }
    }
    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession _: URLSession) {
        MainActor.assumeIsolated {
            Self.reveil?()
            Self.reveil = nil
        }
    }
}
