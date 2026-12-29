import Foundation
import Security

/// Le trousseau de l’iPhone garde les codes et la clé TMDB. Certaines façons de signer l’appli en ferment l’accès : ils vont alors dans un fichier que l’iPhone chiffre, et que Velvo seule peut lire.
enum Coffre {
    private static func requete(_ nom: String) -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.velvo.tv", kSecAttrAccount as String: nom] }
    private static func secours(_ nom: String) -> URL { Fichiers.dossier.appending(path: "coffre-\(nom)") }

    static func lire(_ nom: String) -> Data? {
        var r: CFTypeRef?
        let q = requete(nom).merging([kSecReturnData as String: true]) { $1 }
        if SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess { return r as? Data }
        return try? Data(contentsOf: secours(nom))
    }

    static func ecrire(_ nom: String, _ donnees: Data?) {
        SecItemDelete(requete(nom) as CFDictionary)
        try? FileManager.default.removeItem(at: secours(nom))
        guard let donnees else { return }
        let q = requete(nom).merging([kSecValueData as String: donnees, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
        if SecItemAdd(q as CFDictionary, nil) != errSecSuccess { try? donnees.write(to: secours(nom), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    }
}

/// Fichiers de l’appli, hors de la sauvegarde iCloud : ils se retrouvent tous chez le fournisseur.
nonisolated enum Fichiers {
    static let dossier: URL = {
        var u = URL.applicationSupportDirectory.appending(path: "velvo")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        return u
    }()
    /// Faux avant le premier déverrouillage de l’iPhone : tout est là, mais rien ne s’ouvre.
    static var lisibles: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["VELVO_VERROU"] != nil { return false }
        #endif
        let temoin = dossier.appending(path: "temoin")
        if (try? Data(contentsOf: temoin)) != nil { return true }
        if FileManager.default.fileExists(atPath: temoin.path(percentEncoded: false)) { return false }
        try? Data("Velvo".utf8).write(to: temoin, options: .completeFileProtectionUntilFirstUserAuthentication)
        return true
    }
    static func lire<T: Decodable>(_ nom: String, _ type: T.Type) -> T? { (try? Data(contentsOf: dossier.appending(path: nom))).flatMap { try? JSONDecoder().decode(type, from: $0) } }
    static func ecrire(_ nom: String, _ x: some Encodable) { try? JSONEncoder().encode(x).write(to: dossier.appending(path: nom), options: .atomic) }
    static func effacer(_ nom: String) { try? FileManager.default.removeItem(at: dossier.appending(path: nom)) }
}
