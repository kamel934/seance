import Foundation
import Synchronization

/// Une panne que l’on peut expliquer à l’écran.
public enum ErreurSource: String, Error, LocalizedError, Sendable {
    case identifiants, expire, refuse, injoignable, illisible, fichier, vide

    public var errorDescription: String? {
        switch self {
        case .identifiants: "Le serveur ne reconnaît pas ce nom d’utilisateur ou ce mot de passe. Vérifie les majuscules."
        case .expire: "Cet abonnement est terminé. Demande un renouvellement à ton fournisseur."
        case .refuse: "Le serveur refuse l’accès. Il bloque peut-être ta connexion : essaie en 5G ou sans VPN."
        case .injoignable: "Le serveur ne répond pas. Vérifie l’adresse et ta connexion."
        case .illisible: "Cette adresse répond, mais pas comme un serveur IPTV. Vérifie-la, port compris."
        case .fichier: "Velvo n’arrive pas à lire cette liste. Importe-la de nouveau, au format M3U."
        case .vide: "Aucune chaîne, aucun film ni aucune série dans cette source."
        }
    }
}

/// Les serveurs qui n’ouvrent qu’aux lecteurs qu’ils connaissent : on s’y présente comme VLC.
private let mefiants = Mutex<Set<String>>([])

/// Téléchargements en mémoire ou sur disque. Une annulation ressort en `CancellationError`, toute autre panne en `ErreurSource`.
public struct Reseau: Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) { self.session = session }

    /// `delai` : silence toléré du serveur, en secondes.
    private func requete(_ adresse: String, _ delai: TimeInterval, _ entetes: [String: String]) throws -> URLRequest {
        guard let url = URL(string: adresse), url.host() != nil else { throw ErreurSource.injoignable }
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: delai)
        if let h = url.host(), mefiants.withLock({ $0.contains(h) }) { r.setValue("VLC/3.0.21 LibVLC/3.0.21", forHTTPHeaderField: "User-Agent") }
        for (cle, valeur) in entetes { r.setValue(valeur, forHTTPHeaderField: cle) }
        return r
    }

    /// Refusée, la demande repart une fois au nom de VLC.
    private func insister<T>(_ adresse: String, _ travail: () async throws -> T) async throws -> T {
        let h = URL(string: adresse)?.host() ?? "", deja = mefiants.withLock { $0.contains(h) }
        do { return try await traduire(travail) }
        catch ErreurSource.refuse where !deja {
            mefiants.withLock { _ = $0.insert(h) }
            do { return try await traduire(travail) } catch {
                mefiants.withLock { _ = $0.remove(h) }
                throw error
            }
        }
    }

    private func traduire<T>(_ travail: () async throws -> T) async throws -> T {
        do { return try await travail() }
        catch let e as ErreurSource { throw e }
        catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            throw ErreurSource.injoignable
        }
    }

    private func verifier(_ reponse: URLResponse) throws {
        switch (reponse as? HTTPURLResponse)?.statusCode ?? 200 {
        case 200..<300: return
        case 404: throw ErreurSource.illisible
        case 400..<500: throw ErreurSource.refuse
        default: throw ErreurSource.injoignable
        }
    }

    public func donnees(_ adresse: String, delai: TimeInterval = 20, entetes: [String: String] = [:]) async throws -> Data {
        try await insister(adresse) {
            let (d, r) = try await session.data(for: requete(adresse, delai, entetes))
            try verifier(r)
            return d
        }
    }

    public func json(_ adresse: String, delai: TimeInterval = 20, entetes: [String: String] = [:]) async throws -> Any {
        var d = try await donnees(adresse, delai: delai, entetes: entetes)
        if d.starts(with: [0xEF, 0xBB, 0xBF]) { d = d.dropFirst(3) }
        if let x = try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed]) { return x }
        // Vieux serveurs : du Latin-1 au lieu d’UTF-8.
        if let s = String(data: d, encoding: .isoLatin1), let x = try? JSONSerialization.jsonObject(with: Data(s.utf8), options: [.fragmentsAllowed]) { return x }
        throw ErreurSource.illisible
    }

    /// Le fichier reçu, à effacer après lecture : une liste peut dépasser cent mégaoctets.
    public func fichier(_ adresse: String, delai: TimeInterval = 60) async throws -> URL {
        try await insister(adresse) {
            let (url, r) = try await session.download(for: requete(adresse, delai, [:]))
            let garde = FileManager.default.temporaryDirectory.appending(path: "velvo-\(UUID().uuidString)")
            try FileManager.default.moveItem(at: url, to: garde)
            do { try verifier(r) } catch {
                try? FileManager.default.removeItem(at: garde)
                throw error
            }
            return garde
        }
    }

    /// Les premiers octets d’une adresse, sans télécharger la suite.
    public func debut(_ adresse: String, octets: Int = 400, delai: TimeInterval = 60) async throws -> Data {
        try await insister(adresse) {
            let (flux, r) = try await session.bytes(for: requete(adresse, delai, [:]))
            defer { flux.task.cancel() }
            try verifier(r)
            var d = Data()
            for try await o in flux {
                d.append(o)
                if d.count >= octets { break }
            }
            return d
        }
    }

    /// Ce que le serveur répond pour cette vidéo ; 0 s’il se tait.
    public func sonder(_ adresse: String, entetes: [String: String] = [:]) async -> Int {
        guard var r = try? requete(adresse, 8, entetes) else { return 0 }
        r.setValue("bytes=0-1", forHTTPHeaderField: "Range")
        guard let (flux, reponse) = try? await session.bytes(for: r) else { return 0 }
        flux.task.cancel()
        return (reponse as? HTTPURLResponse)?.statusCode ?? 0
    }
}

/// Texte UTF-8 ou, à défaut, Latin-1 : aucun octet n’est illisible.
func enTexte(_ d: Data) -> String { String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) ?? "" }
