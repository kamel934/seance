import Foundation

/// Là où l’appli va chercher chaînes, films et séries.
public enum Acces: Codable, Equatable, Sendable {
    /// `serveur` : adresse sans barre finale, http://exemple.tv:8080
    case xtream(serveur: String, utilisateur: String, motDePasse: String)
    case m3u(lien: String, guide: String?)
    /// `garde` : nom de la copie dans les documents de l’appli, dont l’emplacement change à chaque mise à jour.
    case fichier(garde: String, nom: String, guide: String?)
}

public struct Source: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var nom: String
    public var acces: Acces
    /// Fin de l’abonnement, quand le fournisseur la donne.
    public var fin: Date?
    public var connexions: Int?
    /// Le fournisseur sait envoyer le direct en HLS (.m3u8), le format de l’iPhone.
    public var hls: Bool?

    public init(id: String, nom: String, acces: Acces, fin: Date? = nil, connexions: Int? = nil, hls: Bool? = nil) {
        (self.id, self.nom, self.acces, self.fin, self.connexions, self.hls) = (id, nom, acces, fin, connexions, hls)
    }
}

private let intrus = Motif(#"[\s"'<>«»]+"#)
private let avecProtocole = Motif(#"^https?://"#, sansCasse: true)
private let protocole = Motif(#"^[a-z]+://"#, sansCasse: true)
private let decoupe = Motif(#"^(https?)://([^/?#]+)([^?#]*)"#, sansCasse: true)
private let hote = Motif(#"^[^\s@]+$"#)
private let pageXtream = Motif(#"/(?:c|get\.php|player_api\.php|panel_api\.php|xmltv\.php|index\.php|live|movie|series)?/*$"#, sansCasse: true)
private let barresFinales = Motif(#"/+$"#)

/// « exemple.tv:8080/c/ » → « http://exemple.tv:8080 »
public func nettoyerServeur(_ saisie: String) -> String? {
    var s = intrus.remplacer(saisie.rogne, par: "")
    if s.isEmpty { return nil }
    if !avecProtocole.correspond(s) { s = "http://" + protocole.remplacer(s, par: "") }
    guard let m = decoupe.premier(s), let p = m[1], let h = m[2], hote.correspond(h) else { return nil }
    return "\(p.lowercased())://\(h.lowercased())\(barresFinales.remplacer(pageXtream.remplacer(m[3] ?? "", par: ""), par: ""))"
}

private let adressePhp = Motif(#"/(?:get|player_api|panel_api|xmltv)\.php$"#, sansCasse: true)

/// Un lien M3U de fournisseur Xtream contient les identifiants : l’accès Xtream est plus rapide et plus complet.
public func xtreamDepuisLien(_ lien: String) -> Acces? {
    let bouts = lien.rogne.components(separatedBy: "?")
    guard bouts.count > 1, !bouts[0].isEmpty, !bouts[1].isEmpty, adressePhp.correspond(bouts[0]) else { return nil }
    func lire(_ nom: String) -> String? {
        guard let v = Motif("(?:^|&)\(nom)=([^&\\s]*)", sansCasse: true).premier(bouts[1])?[1], !v.isEmpty else { return nil }
        return v.removingPercentEncoding ?? v
    }
    guard let serveur = nettoyerServeur(bouts[0]), let utilisateur = lire("username"), let motDePasse = lire("password") else { return nil }
    return .xtream(serveur: serveur, utilisateur: utilisateur, motDePasse: motDePasse)
}

private enum Champ: CaseIterable { case utilisateur, motDePasse, serveur, port }
private let etiquettesChamps: [Champ: Motif] = [
    .utilisateur: Motif(#"^(?:nom d utilisateur|nom utilisateur|utilisateur|identifiant|login|user ?name|user|usuario|compte|id)$"#),
    .motDePasse: Motif(#"^(?:mot de passe|mdp|password|pass ?word|pass|pwd|code|contrasena)$"#),
    .serveur: Motif(#"^(?:(?:serveur|server|host|hote|portail|portal|dns|adresse|url)(?: (?:du serveur|serveur|server|url|xtream|http|host|dns|principal))*)$"#),
    .port: Motif(#"^port$"#),
]
private let blocsColles = Motif(#"(output=(?:mpegts|ts|m3u8|hls|rtmp))(?=[A-Z])"#)
private let sansChasse = Motif(#"[\u200b-\u200f\ufeff]"#)
private let liensVus = Motif(#"https?://[^\s"'<>«»]+"#, sansCasse: true)
private let coupeLignes = Motif(#"[\r\n]+|\s[|;]\s"#)
private let debutLien = Motif(#"^(https?):"#, sansCasse: true)
private let nomEtValeur = Motif(#"^([^:=]{1,60}?)\s*[:=]+\s*(.*)$"#)
private let precisions = Motif(#"\([^)]*\)|\*+"#)
private let politesses = Motif(#"^(?:votre|your|xtream(?: codes?)?|iptv) "#)
private let miseEnForme = Motif(#"[*`]+"#)
private let portFinal = Motif(#":\d+$"#)
private let pasUnChiffre = Motif(#"\D"#)
private let lienM3u = Motif(#"\.m3u8?(?:$|\?)|type=m3u|/playlist|get\.php"#, sansCasse: true)
private let lienGuide = Motif(#"xmltv|epg|\.xml(?:\.gz)?(?:$|\?)"#, sansCasse: true)
/// Tient la place des « : » d’un lien pendant qu’on cherche ceux qui séparent un nom de sa valeur.
private let bouchon = "\u{1}"

/// Lit le message envoyé par un fournisseur, quelles que soient sa langue et sa mise en forme,
/// et en tire de quoi remplir les champs.
public func lireMessage(_ message: String) -> Acces? {
    // Certains messages collent deux blocs : « …output=mpegtsXtream Codes: »
    let texte = sansChasse.remplacer(blocsColles.remplacer(message, par: "$1\n"), par: "")
    let liens = liensVus.tous(texte).map(\.tout)
    func premierMot(_ s: String) -> String? { s.split(whereSeparator: \.isWhitespace).first.map(String.init) }

    var champs: [Champ: String] = [:]
    var attendu: Champ?
    for ligne in coupeLignes.couper(texte).map(\.rogne) where !ligne.isEmpty {
        let m = nomEtValeur.premier(debutLien.remplacer(ligne, par: "$1\(bouchon)"))
        let nom = politesses.remplacer(plat(precisions.remplacer(m?[1] ?? ligne, par: " ")), par: "")
        let valeur = miseEnForme.remplacer((m?[2] ?? "").replacingOccurrences(of: bouchon, with: ":"), par: "").rogne
        if let champ = Champ.allCases.first(where: { etiquettesChamps[$0]?.correspond(nom) == true }) {
            if !valeur.isEmpty, champs[champ] == nil { champs[champ] = premierMot(valeur) }
            attendu = valeur.isEmpty ? champ : nil
        } else if let champ = attendu, m == nil {
            if champs[champ] == nil { champs[champ] = premierMot(ligne) }
            attendu = nil
        }
    }

    var serveur = champs[.serveur].flatMap(nettoyerServeur)
    if let s = serveur, let port = champs[.port], !portFinal.correspond(s) { serveur = "\(s):\(pasUnChiffre.remplacer(port, par: ""))" }
    if let serveur, let u = champs[.utilisateur], let p = champs[.motDePasse] { return .xtream(serveur: serveur, utilisateur: u, motDePasse: p) }

    for l in liens { if let x = xtreamDepuisLien(l) { return x } }
    if let m3u = liens.first(where: lienM3u.correspond) {
        return .m3u(lien: m3u, guide: liens.first { $0 != m3u && lienGuide.correspond($0) })
    }
    if let u = champs[.utilisateur], let p = champs[.motDePasse], let l = liens.first, let s = nettoyerServeur(l) {
        return .xtream(serveur: s, utilisateur: u, motDePasse: p)
    }
    return nil
}
