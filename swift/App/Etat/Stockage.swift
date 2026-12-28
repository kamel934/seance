import Foundation
import Security

/// Le trousseau de l’iPhone : les codes et la clé TMDB n’en sortent jamais.
enum Coffre {
    private static func requete(_ nom: String) -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.velvo.tv", kSecAttrAccount as String: nom] }

    static func lire(_ nom: String) -> Data? {
        var r: CFTypeRef?
        let q = requete(nom).merging([kSecReturnData as String: true]) { $1 }
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }

    static func ecrire(_ nom: String, _ donnees: Data?) {
        SecItemDelete(requete(nom) as CFDictionary)
        guard let donnees else { return }
        let q = requete(nom).merging([kSecValueData as String: donnees, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
        SecItemAdd(q as CFDictionary, nil)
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
    static func lire<T: Decodable>(_ nom: String, _ type: T.Type) -> T? { (try? Data(contentsOf: dossier.appending(path: nom))).flatMap { try? JSONDecoder().decode(type, from: $0) } }
    static func ecrire(_ nom: String, _ x: some Encodable) { try? JSONEncoder().encode(x).write(to: dossier.appending(path: nom), options: .atomic) }
    static func effacer(_ nom: String) { try? FileManager.default.removeItem(at: dossier.appending(path: nom)) }
}
