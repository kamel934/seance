import Foundation

// De quoi lancer une vidéo : quelle adresse demander, avec quel lecteur, et que dire quand elle ne démarre pas.

public enum GenreVideo: String, Codable, Sendable { case direct, film, episode, rejeu }
/// Le lecteur d’Apple gère AirPlay et l’image dans l’image ; VLC lit tous les formats.
public enum Moteur: Sendable { case apple, vlc }

public struct Essai: Sendable, Equatable {
    public var adresse: String
    public var moteur: Moteur
    public var hls: Bool
    public var entetes: [String: String]
    public var version: Version?
    public init(adresse: String, moteur: Moteur, hls: Bool, entetes: [String: String] = [:], version: Version? = nil) {
        (self.adresse, self.moteur, self.hls, self.entetes, self.version) = (adresse, moteur, hls, entetes, version)
    }
}

private let lusParApple: Set<String> = ["mp4", "m4v", "mov", "m3u8", "mp3", "aac"]
public func luParApple(_ ext: String) -> Bool { lusParApple.contains(ext) }

private func adresseXtream(_ acces: Acces, _ dossier: String, _ flux: String, _ ext: String) -> String? {
    guard case let .xtream(s, u, p) = acces else { return nil }
    return "\(s)/\(dossier)/\(u.encode)/\(p.encode)/\(flux).\(ext)"
}

/// « http://serveur/moi/secret/42.ts » vient d’un serveur Xtream : le même direct existe en HLS.
private let commeXtream = Motif(#"^(https?://[^/]+)/(?:live/)?([^/?]+)/([^/?]+)/(\d+)(?:\.ts)?$"#, sansCasse: true)

private func essais(_ genre: GenreVideo, _ v: Version, _ source: Source) -> [Essai] {
    func essai(_ adresse: String, _ moteur: Moteur, hls: Bool = false) -> Essai { Essai(adresse: adresse, moteur: moteur, hls: hls, entetes: v.entetes ?? [:], version: v) }
    if let flux = v.flux, case .xtream = source.acces {
        if genre == .direct {
            guard let m3u8 = adresseXtream(source.acces, "live", flux, "m3u8"), let ts = adresseXtream(source.acces, "live", flux, "ts") else { return [] }
            let hls = essai(m3u8, .apple, hls: true), brut = essai(ts, .vlc)
            return source.hls == false ? [brut, hls] : [hls, brut]
        }
        let ext = v.ext ?? "mp4"
        guard let a = adresseXtream(source.acces, genre == .film ? "movie" : "series", flux, ext) else { return [] }
        return (luParApple(ext) ? [essai(a, .apple, hls: ext == "m3u8")] : []) + [essai(a, .vlc)]
    }
    guard let a = v.adresse else { return [] }
    let brut = essai(a, .vlc)
    var apple: Essai?
    if genre == .direct, let x = commeXtream.premier(a) { apple = essai("\(x[1] ?? "")/live/\(x[2] ?? "")/\(x[3] ?? "")/\(x[4] ?? "").m3u8", .apple, hls: true) }
    else if a.lowercased().hasPrefix("http"), v.ext.map(luParApple) ?? (genre == .direct) { apple = essai(a, .apple, hls: v.ext == nil || v.ext == "m3u8") }
    guard let apple else { return [brut] }
    return [apple, brut]
}

/// Tout ce qu’il est raisonnable d’essayer, dans l’ordre ; vide si rien n’est lisible ici.
public func essais(_ genre: GenreVideo, _ versions: [Version], _ sources: [Source], choisie: Version? = nil) -> [Essai] {
    let ordre = choisie.map { c in [c] + versions.filter { $0 != c } } ?? versions
    return ordre.flatMap { v in sources.first { $0.id == v.source }.map { essais(genre, v, $0) } ?? [] }
}

/// Un essai qui n’a rien donné.
public struct Echec: Sendable, Equatable {
    public var essai: Essai
    /// Le son passait, pas l’image : le lecteur ne connaît pas ce format.
    public var sansImage: Bool
    /// Rien n’est venu à temps, sans que le lecteur ait dit non.
    public var lent: Bool
    /// L’autre lecteur a été choisi à la main.
    public var voulu: Bool
    public init(_ essai: Essai, sansImage: Bool = false, lent: Bool = false, voulu: Bool = false) { (self.essai, self.sansImage, self.lent, self.voulu) = (essai, sansImage, lent, voulu) }
}

/// Ce que l’iPhone n’a pas su montrer lui-même et que VLC a ouvert : une chaîne en H.265, un fournisseur qui annonce le HLS sans le servir.
/// VLC y passe ensuite le premier, le temps d’une semaine ; pour de bon, si on l’a choisi à la main.
public struct HabitudesHls: Codable, Sendable, Equatable {
    private struct Ratee: Codable, Sendable, Equatable {
        var source: String, date: Date
        /// C’est le format de la chaîne qui coince, pas le fournisseur.
        var format: Bool
        /// Une chaîne lourde, que l’iPhone n’a pas su montrer : celles du même fournisseur sont sans doute au même format.
        var lourde: Bool
    }
    /// Par chaîne.
    private var ratees: [String: Ratee] = [:]
    /// Par fournisseur : la dernière fois que le HLS a marché.
    private var reussites: [String: Date] = [:]
    /// Les chaînes lourdes que l’iPhone montre bien lui-même.
    private var montrees: Set<String> = []
    public init() {}

    /// `e` montre une image ; les autres, avant lui, n’avaient rien donné.
    public mutating func retenir(_ e: Essai, apres echecs: [Echec], date: Date = Date()) {
        guard let v = e.version else { return }
        let cle = Self.cle(v), lourde = Self.lourde(v)
        if e.hls {
            ratees[cle] = nil
            reussites[v.source] = date
            if lourde { montrees.insert(cle) }
        } else if let r = echecs.first(where: { $0.essai.hls && $0.essai.version == v }) {
            ratees = ratees.filter { Self.recent($0.value.date, date) }
            ratees[cle] = Ratee(source: v.source, date: r.voulu ? .distantFuture : date, format: r.sansImage || lourde, lourde: lourde && !r.voulu)
            montrees.remove(cle)
        }
    }

    /// Les mêmes essais, avec VLC d’abord là où l’iPhone n’a rien montré.
    public func ranger(_ l: [Essai], date: Date = Date()) -> [Essai] {
        var r = l
        for i in r.indices.dropLast() where r[i].hls && !r[i + 1].hls {
            if let v = r[i].version, v == r[i + 1].version, vlcDAbord(v, date) { r.swapAt(i, i + 1) }
        }
        return r
    }

    /// Une chaîne lourde ratée annonce les autres. Deux chaînes ordinaires ratées sans une réussite depuis : c’est le fournisseur.
    private func vlcDAbord(_ v: Version, _ date: Date) -> Bool {
        let cle = Self.cle(v), siennes = ratees.values.filter { $0.source == v.source && Self.recent($0.date, date) }
        if let r = ratees[cle], Self.recent(r.date, date) { return true }
        if Self.lourde(v), !montrees.contains(cle), siennes.contains(where: \.lourde) { return true }
        let depuis = reussites[v.source] ?? .distantPast
        return siennes.filter { !$0.format && $0.date > depuis }.count >= 2
    }

    /// Annoncée en 4K ou en H.265.
    private static func lourde(_ v: Version) -> Bool { v.hevc || v.qualite == .uhd }
    private static func recent(_ d: Date, _ maintenant: Date) -> Bool { maintenant.timeIntervalSince(d) < 7 * 86_400 }
    /// Une empreinte, jamais l’adresse : elle contient souvent les codes.
    private static func cle(_ v: Version) -> String {
        let n = (v.flux ?? v.adresse ?? "").utf8.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        return v.source + "|" + String(n, radix: 36)
    }
}

public struct EssaiTele: Sendable, Equatable {
    public var adresse: String
    /// Type MIME.
    public var type: String
}

private let typesTele = ["mp4": "video/mp4", "m4v": "video/mp4", "mov": "video/mp4", "mkv": "video/x-matroska", "webm": "video/webm"]
private let typeHls = "application/x-mpegurl"

/// Adresses à donner à un Chromecast : la version choisie, puis la même langue, et à langue égale les formats les plus sûrs, HLS et MP4.
public func essaisTele(_ m: Media, _ sources: [Source]) -> [EssaiTele] {
    if let a = m.adresse { return [EssaiTele(adresse: a, type: typeHls)] }
    if m.genre == .rejeu { return [] }
    func parle(_ v: Version?) -> String? { v?.langue?.rawValue ?? (v?.pays == "FR" ? "VF" : v?.pays) }
    let voulue = m.choisie ?? m.versions.first
    func rang(_ e: Essai) -> Int {
        let choisie = m.choisie != nil && e.version == m.choisie
        return (choisie ? 0 : voulue != nil && parle(e.version) == parle(voulue) ? 1 : 3) + (e.moteur == .apple || choisie ? 0 : 1)
    }
    var l: [EssaiTele] = []
    for e in trierStable(essais(m.genre, m.versions, sources, choisie: m.choisie), { rang($0) < rang($1) }) {
        guard let u = URL(string: e.adresse), u.scheme?.hasPrefix("http") == true, !l.contains(where: { $0.adresse == e.adresse }) else { continue }
        if let type = e.hls ? typeHls : typesTele[u.pathExtension.lowercased()] { l.append(EssaiTele(adresse: e.adresse, type: type)) }
    }
    return l
}

private let debutRejeu = Motif(#"^(\d{4}-\d\d-\d\d) (\d\d):(\d\d)"#)

/// Programme passé, chez un fournisseur qui garde ses chaînes quelques jours.
public func adresseRejeu(_ source: Source, flux: String, _ p: Programme) -> String? {
    guard let m = debutRejeu.premier(p.rejeu ?? ""), case let .xtream(s, u, mdp) = source.acces else { return nil }
    return "\(s)/timeshift/\(u.encode)/\(mdp.encode)/\(Int((p.duree / 60).rounded()))/\(m[1] ?? ""):\(m[2] ?? "")-\(m[3] ?? "")/\(flux).m3u8"
}

// MARK: - Langues et définitions

private let nomsLangues: [(codes: Set<String>, nom: String)] = [
    (["fr", "fre", "fra"], "Français"), (["en", "eng"], "Anglais"), (["ar", "ara"], "Arabe"), (["es", "spa"], "Espagnol"), (["de", "ger", "deu"], "Allemand"),
    (["it", "ita"], "Italien"), (["pt", "por"], "Portugais"), (["nl", "dut", "nld"], "Néerlandais"), (["tr", "tur"], "Turc"), (["ru", "rus"], "Russe"),
    (["pl", "pol"], "Polonais"), (["ja", "jpn"], "Japonais"), (["ko", "kor"], "Coréen"), (["zh", "chi", "zho"], "Chinois"), (["hi", "hin"], "Hindi"),
    (["ro", "rum", "ron"], "Roumain"), (["el", "gre", "ell"], "Grec"), (["he", "heb"], "Hébreu"), (["sv", "swe"], "Suédois"), (["da", "dan"], "Danois"),
    (["no", "nor", "nb", "nob"], "Norvégien"), (["fi", "fin"], "Finnois"), (["cs", "cze", "ces"], "Tchèque"), (["hu", "hun"], "Hongrois"),
]
private func codeCourt(_ c: String) -> String { c.lowercased().split(whereSeparator: { "-_".contains($0) }).first.map(String.init) ?? "" }
private func langueDe(_ c: String) -> String? { nomsLangues.first { $0.codes.contains(codeCourt(c)) }?.nom }

/// Noms que les fichiers répètent en anglais ou en code, sans rien apprendre de plus.
private let repete = Motif(#"^(?:[a-z]{2,3}|french|english|arabic|spanish|german|italian|portuguese|dutch|turkish|russian|polish|japanese|korean|chinese|hindi|romanian|greek|hebrew|swedish|danish|norwegian|finnish|czech|hungarian|fran[cç]ais|anglais|arabe|espagnol|allemand|italien|portugais|n[ée]erlandais|turc|russe|polonais|japonais|unknown|undefined|track ?\d*|piste ?\d*)(?: ?\([a-z \-]+\))?$"#, sansCasse: true)

/// Nom d’une piste audio ou de sous-titres : « Français », « Français, VFF Atmos », « Piste 3 ».
public func nomLangue(_ code: String, _ nom: String, _ numero: Int) -> String {
    let n = nom.rogne
    let l = [langueDe(code), n.isEmpty || repete.correspond(n) ? nil : n].compactMap { $0 }
    return !l.isEmpty ? l.joined(separator: ", ") : n.isEmpty ? "Piste \(numero)" : n
}

/// Vrai si une piste est dans la langue voulue, quelle que soit la façon d’écrire son code.
public func dansLaLangue(_ code: String, _ voulue: String) -> Bool { codeCourt(code) == codeCourt(voulue) || (langueDe(code) != nil && langueDe(code) == langueDe(voulue)) }

/// « 1080p » : la largeur compte, car beaucoup de films sont moins hauts que leur format.
public func nomDefinition(_ t: CGSize) -> String {
    let large = max(t.width, t.height * 16 / 9)
    if large >= 3200 { return "4K" }
    return "\([1440, 1080, 720, 576, 480, 360].first { large >= Double($0) * 16 / 9 * 0.9 } ?? Int(t.height))p"
}

// MARK: - Pannes

public struct Panne: Sendable, Equatable {
    public var titre: String
    public var detail: String
    /// Réessayer n’y changera rien.
    public var definitive = false
}

/// Le serveur ne veut pas, pour l’instant : trop de lectures à la fois, le plus souvent.
func estUnRefus(_ code: Int) -> Bool { (400..<500).contains(code) && code != 404 && code != 410 }

/// Pourquoi la vidéo ne démarre pas. `code` : réponse du serveur, 0 s’il se tait. `format` : AirPlay ne sait pas l’envoyer.
public func direPanne(_ genre: GenreVideo, code: Int? = nil, format: String? = nil) -> Panne {
    let direct = genre == .direct
    let (ce, parti) = switch genre {
    case .direct: ("Cette chaîne", "Cette chaîne n’émet pas en ce moment")
    case .film: ("Ce film", "Ce film n’est plus sur le serveur")
    case .episode: ("Cet épisode", "Cet épisode n’est plus sur le serveur")
    case .rejeu: ("Ce programme", "Ce programme n’est plus à revoir")
    }
    if let format { return Panne(titre: "\(direct ? "Flux" : "Fichier") \(format.uppercased())", detail: "AirPlay ne sait pas envoyer ce format. Regarde sur l’iPhone, ou utilise « Recopie de l’écran » dans le centre de contrôle.", definitive: true) }
    switch code {
    case nil: return Panne(titre: "\(ce) n’est plus disponible", detail: "La source qui \(direct ? "la" : "le") proposait a été retirée ou a changé.", definitive: true)
    case 0: return Panne(titre: "Le serveur ne répond pas", detail: "Vérifie ta connexion, puis réessaie.")
    case 404, 410: return Panne(titre: parti, detail: direct ? "Essaie une autre chaîne, ou réessaie plus tard." : "Le fournisseur l’a peut-être remplacé : actualise ta source dans les réglages.")
    case .some(500...): return Panne(titre: direct ? parti : "Le serveur a un problème", detail: "Réessaie dans quelques minutes.")
    case .some(400...): return Panne(titre: "Le serveur refuse la lecture", detail: "Ton abonnement est peut-être déjà utilisé sur un autre appareil. Ferme l’autre lecture, puis réessaie.")
    default: return Panne(titre: "\(ce) n’est pas lisible sur l’iPhone", detail: "Le serveur répond, mais l’image n’arrive pas.")
    }
}

/// Pourquoi la télé ne montre rien. `lisible` : au moins une adresse a pu être essayée.
public func direPanneTele(_ genre: GenreVideo, lisible: Bool) -> Panne {
    let (ce, le) = switch genre { case .direct: ("cette chaîne", "la"); case .film: ("ce film", "le"); case .episode: ("cet épisode", "le"); case .rejeu: ("ce programme", "le") }
    return lisible ? Panne(titre: "La télé n’a pas réussi à lire \(ce)", detail: "Réessaie, ou regarde-\(le) sur l’iPhone.")
        : Panne(titre: "Les Chromecast ne savent pas lire \(ce)", detail: "Son format n’est pas prévu pour la télé. Regarde-\(le) sur l’iPhone.", definitive: true)
}
