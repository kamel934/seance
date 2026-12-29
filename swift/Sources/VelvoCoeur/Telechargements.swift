import Foundation
import Observation

// Films et épisodes gardés sur l’iPhone : une file, un seul à la fois, car chaque téléchargement occupe un écran de l’abonnement.
// Ne connaît ni les fichiers ni le réseau : elle parle à un `Magasin`, branché ailleurs.

public struct Telechargement: Codable, Sendable, Equatable, Identifiable {
    public enum Etat: String, Codable, Sendable { case attente, cours, pause, fini, echec }
    /// « film:ID », « serie:ID:S:E » : la clé du média.
    public var cle: String
    public var repere: Repere
    public var sousTitre: String?
    public var affiche: String?
    /// Version gardée, sans son adresse : elle contient souvent des codes.
    public var version: Version
    public var ext: String
    /// Nom du fichier : son dossier change quand l’appli est mise à jour.
    public var fichier: String
    /// Octets.
    public var recu: Int64 = 0
    public var total: Int64 = 0
    public var etat = Etat.attente
    public var erreur: String?
    public var date: Date

    public var id: String { cle }
    public var progression: Double { total > 0 ? min(1, Double(recu) / Double(total)) : 0 }
    /// Pas si l’utilisateur a choisi une autre version depuis.
    public func convient(_ choisie: Version?) -> Bool { etat == .fini && (choisie == nil || choisie?.signature == version.signature) }
}

/// Une adresse à garder.
public struct Candidat: Sendable, Equatable {
    public var adresse: String
    public var ext: String
    public var entetes: [String: String]
    public var version: Version
}

/// Ce que répond le serveur pour cette adresse ; code 0 s’il se tait.
public struct Reponse: Sendable, Equatable {
    public var code: Int
    public var type: String?
    public var taille: Int64?
    public init(code: Int, type: String? = nil, taille: Int64? = nil) { (self.code, self.type, self.taille) = (code, type, taille) }
}

@MainActor public protocol Magasin: AnyObject {
    /// Vrai si le fichier est arrivé, faux si on l’a mis en pause ; échoue si le transfert est coupé.
    func lancer(_ fichier: String, _ c: Candidat, avancer: @escaping (_ recu: Int64, _ total: Int64) -> Void) async throws -> Bool
    func pause(_ fichier: String)
    /// Arrête le transfert et efface tout ce qui en reste.
    func effacer(_ fichier: String)
    /// Octets gardés ; 0 si le fichier n’existe pas.
    func taille(_ fichier: String) -> Int64
    /// Octets libres sur l’iPhone.
    func libre() -> Int64
}

public enum Refus {
    public static let interdit = "Ton fournisseur refuse ce téléchargement. Si une vidéo est en cours ailleurs, arrête-la, puis réessaie."
    public static let absent = "Ce fichier n’est plus chez ton fournisseur."
    public static let muet = "Le serveur ne répond pas. Vérifie ta connexion, puis réessaie."
    public static let format = "Ce titre n’existe pas dans un format que l’iPhone peut garder."
    public static let place = "Il n’y a plus assez de place sur l’iPhone."
    public static let coupe = "Le téléchargement a été coupé."
    public static let efface = "L’iPhone a effacé ce fichier pour faire de la place."
}

private let pageWeb = Motif(#"^(?:text|application/(?:json|xml|xhtml))"#, sansCasse: true)
/// Le serveur donne-t-il vraiment la vidéo ? Beaucoup répondent « tout va bien » avec une page d’explication.
public func direRefus(_ r: Reponse) -> String? {
    if r.code == 0 || r.code >= 500 { return Refus.muet }
    if r.code == 404 || r.code == 410 { return Refus.absent }
    if r.code != 200, r.code != 206 { return Refus.interdit }
    return pageWeb.correspond(r.type ?? "") ? Refus.interdit : nil
}

/// La version voulue, puis les autres dans la même langue ; jamais de HLS, qui n’est pas un fichier.
public func candidats(_ genre: GenreVideo, _ versions: [Version], voulue: Version, _ sources: [Source]) -> [Candidat] {
    let choisie = versions.retrouver(voulue.signature)
    var vues: Set<String> = []
    return essais(genre, versions.filter { $0 == choisie || ($0.langue == voulue.langue && $0.pays == voulue.pays) }, sources, choisie: choisie).compactMap { e in
        guard !e.hls, e.adresse.lowercased().hasPrefix("http"), let v = e.version, vues.insert(e.adresse).inserted else { return nil }
        return Candidat(adresse: e.adresse, ext: v.ext ?? "mp4", entetes: e.entetes, version: v)
    }
}

@MainActor @Observable public final class FileTelechargements {
    public struct Dehors {
        public var magasin: any Magasin
        /// Adresses possibles pour ce titre, la meilleure d’abord.
        public var candidats: @MainActor (Telechargement) async -> [Candidat]
        public var sonder: @MainActor (Candidat) async -> Reponse
        public var ecrire: ([Telechargement]) -> Void
        public init(magasin: any Magasin, candidats: @escaping @MainActor (Telechargement) async -> [Candidat], sonder: @escaping @MainActor (Candidat) async -> Reponse, ecrire: @escaping ([Telechargement]) -> Void) {
            (self.magasin, self.candidats, self.sonder, self.ecrire) = (magasin, candidats, sonder, ecrire)
        }
    }

    public private(set) var liste: [Telechargement]
    @ObservationIgnored private let dehors: Dehors
    @ObservationIgnored private var actif: String?
    /// De la place pour le système et le reste.
    private static let reserve: Int64 = 500_000_000

    /// Après un redémarrage, ce qui était en route repart de là où il en était.
    public init(_ gardes: [Telechargement], _ dehors: Dehors) {
        self.dehors = dehors
        liste = gardes.map { t in
            var t = t
            let taille = dehors.magasin.taille(t.fichier)
            switch t.etat {
            case .cours:
                // Le système a pu finir le transfert pendant que l’appli était fermée.
                if taille > 0, t.total == 0 || Double(taille) >= Double(t.total) * 0.98 { (t.etat, t.recu, t.total) = (.fini, taille, taille) } else { t.etat = .attente }
            case .fini where taille == 0: (t.etat, t.erreur, t.recu) = (.echec, Refus.efface, 0)
            default: break
            }
            return t
        }
        suivre()
    }

    public func trouver(_ cle: String) -> Telechargement? { liste.first { $0.cle == cle } }

    public func ajouter(_ m: Media, _ version: Version, affiche: String?, date: Date = Date()) {
        guard let repere = m.repere, trouver(m.cle) == nil else { return }
        let ext = version.ext ?? "mp4"
        liste.append(Telechargement(cle: m.cle, repere: repere, sousTitre: m.sousTitre, affiche: affiche, version: nettoyer(version), ext: ext, fichier: nomFichier(m.cle, ext), date: date))
        enregistrer()
        suivre()
    }

    public func pause(_ cle: String) {
        guard let t = trouver(cle), t.etat == .cours || t.etat == .attente else { return }
        changer(cle) { $0.etat = .pause }
        dehors.magasin.pause(t.fichier)
    }

    public func reprendre(_ cle: String) {
        guard let t = trouver(cle), t.etat == .pause || t.etat == .echec else { return }
        changer(cle) { ($0.etat, $0.erreur) = (.attente, nil) }
        suivre()
    }

    public func retirer(_ cle: String) {
        guard let t = trouver(cle) else { return }
        liste.removeAll { $0.cle == cle }
        enregistrer()
        dehors.magasin.effacer(t.fichier)
    }

    // MARK: Dedans

    private func enregistrer() { dehors.ecrire(liste) }
    private func changer(_ cle: String, garder: Bool = true, _ faire: (inout Telechargement) -> Void) {
        guard let i = liste.firstIndex(where: { $0.cle == cle }) else { return }
        faire(&liste[i])
        if garder { enregistrer() }
    }
    private func nettoyer(_ v: Version) -> Version {
        var v = v
        (v.adresse, v.entetes, v.flux) = (nil, nil, nil)
        return v
    }
    private func nomFichier(_ cle: String, _ ext: String) -> String {
        let lisible = String(plat(cle).map { $0.isLetter || $0.isNumber ? $0 : "-" }.prefix(60))
        return "\(lisible)-\(String(cle.utf16.reduce(UInt32(7)) { $0 &* 31 &+ UInt32($1) }, radix: 36)).\(ext)"
    }

    private func suivre() {
        guard actif == nil, let t = liste.first(where: { $0.etat == .attente }) else { return }
        actif = t.cle
        Task {
            await traiter(t)
            actif = nil
            suivre()
        }
    }

    private func traiter(_ t: Telechargement) async {
        let cle = t.cle
        /// Mis en pause ou supprimé entre-temps.
        func abandonne() -> Bool { trouver(cle)?.etat != .cours }
        func rater(_ e: String) { if !abandonne() { changer(cle) { ($0.etat, $0.erreur) = (.echec, e) } } }
        changer(cle) { ($0.etat, $0.erreur) = (.cours, nil) }
        var refus = Refus.format
        for c in await dehors.candidats(t) {
            let r = await dehors.sonder(c)
            if abandonne() { return }
            if let non = direRefus(r) {
                refus = non
                // Un serveur muet le restera pour les autres versions.
                if r.code == 0 { break }
                continue
            }
            if let taille = r.taille, taille + Self.reserve > dehors.magasin.libre() { return rater(Refus.place) }
            let fichier = nomFichier(cle, c.ext)
            if fichier != t.fichier { dehors.magasin.effacer(t.fichier) }
            changer(cle) { ($0.fichier, $0.ext, $0.version, $0.total) = (fichier, c.ext, nettoyer(c.version), r.taille ?? $0.total) }
            do {
                let fini = try await dehors.magasin.lancer(fichier, c) { [weak self] recu, total in
                    self?.changer(cle, garder: false) { if $0.etat == .cours { ($0.recu, $0.total) = (recu, total > 0 ? total : r.taille ?? 0) } }
                }
                if abandonne() { return }
                if !fini { return changer(cle) { $0.etat = .pause } }
                let taille = dehors.magasin.taille(fichier)
                // Coupé avant la fin sans que personne ne le dise.
                if taille == 0 || Double(taille) < Double(r.taille ?? 0) * 0.98 { return rater(Refus.coupe) }
                changer(cle) { ($0.etat, $0.recu, $0.total) = (.fini, taille, taille) }
            } catch { rater(Refus.coupe) }
            return
        }
        rater(refus)
    }
}

/// De quoi lire un titre gardé quand le catalogue ne le connaît plus, ou sans connexion.
public func mediaGarde(_ t: Telechargement, parmi tous: [Telechargement], depart: Double) -> Media {
    let r = t.repere
    func rang(_ x: Repere) -> Int { (x.saison ?? 0) * 10_000 + (x.numero ?? 0) }
    let apres = r.genre == .episode ? tous.filter { $0.etat == .fini && $0.repere.genre == .episode && $0.repere.id == r.id && rang($0.repere) > rang(r) }.min { rang($0.repere) < rang($1.repere) } : nil
    return Media(cle: t.cle, genre: r.genre == .film ? .film : .episode, titre: r.titre, sousTitre: t.sousTitre, image: r.image, versions: [t.version], depart: depart, repere: r, suivant: apres?.repere)
}
