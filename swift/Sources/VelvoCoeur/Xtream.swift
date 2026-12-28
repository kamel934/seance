import Foundation

// Client des serveurs « Xtream Codes ». Leurs réponses sont peu fiables : tout champ peut manquer ou changer de type.

typealias Objet = [String: Any]

func objet(_ x: Any?) -> Objet { x as? Objet ?? [:] }
func liste(_ x: Any?) -> [Objet] {
    if let l = x as? [Any] { return l.compactMap { $0 as? Objet } }
    // Certains serveurs numérotent les lignes au lieu d’envoyer un tableau.
    return objet(x).sorted { ($0.key as NSString).integerValue < ($1.key as NSString).integerValue }.compactMap { $0.value as? Objet }
}
func texte(_ x: Any?) -> String? {
    let s = (x as? String)?.rogne ?? (x as? NSNumber)?.stringValue ?? ""
    return s.isEmpty || s == "null" || s == "N/A" ? nil : s
}
func nombre(_ x: Any?) -> Double? {
    let n = (x as? String).map { Double($0.rogne.replacingOccurrences(of: ",", with: ".")) } ?? (x as? NSNumber)?.doubleValue
    return n.flatMap { $0.isFinite ? $0 : nil }
}
func positif(_ x: Any?) -> Double? { nombre(x).flatMap { $0 > 0 ? $0 : nil } }
/// Un nombre démesuré ne doit pas faire tomber l’appli.
func entier(_ x: Any?) -> Int? { nombre(x).flatMap { Int(exactly: $0.rounded(.towardZero)) } }

private let adresseWeb = Motif(#"^https?://"#, sansCasse: true)
private let quatreChiffres = Motif(#"(?:19|20)\d\d"#)
private let coupeGenres = Motif(#"\s*[,/|;]\s*"#)
private let horloge = Motif(#"^(\d+):(\d\d):(\d\d)$"#)
private let videoYoutube = Motif(#"(?:v=|youtu\.be/|embed/)([\w-]{11})"#)
private let cleYoutube = Motif(#"^[\w-]{11}$"#)

private func image(_ x: Any?) -> String? { texte(x).flatMap { adresseWeb.correspond($0) ? $0 : nil } }
private func premiereImage(_ x: Any?) -> String? { image((x as? [Any])?.first ?? x) }
private func noteSur10(_ x: Any?) -> Double? { positif(x).flatMap { $0 <= 10 ? ($0 * 10).rounded() / 10 : nil } }
private func annee(_ x: Any?) -> Int? { texte(x).flatMap { quatreChiffres.premier($0) }.flatMap { Int($0.tout) } }
private func genres(_ x: Any?) -> [String]? {
    let l = coupeGenres.couper(texte(x) ?? "").filter { !$0.isEmpty }
    return l.isEmpty ? nil : l
}
private func tmdb(_ x: Objet) -> String? {
    let v = x["tmdb"].flatMap { $0 is NSNull ? nil : $0 } ?? x["tmdb_id"]
    return positif(v) == nil ? nil : texte(v)
}

extension String {
    /// À placer dans une adresse, comme `encodeURIComponent`.
    var encode: String { addingPercentEncoding(withAllowedCharacters: Self.sures) ?? self }
    private static let sures = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
}

public struct Compte: Sendable, Equatable {
    public var fin: Date?
    public var connexions: Int?
    /// Le direct est proposé en HLS, le format que l’iPhone lit seul.
    public var hls = true
}

public struct Fiche: Codable, Sendable, Equatable {
    public var resume: String?
    /// En secondes.
    public var duree: Double?
    public var realisation: String?
    public var avec: String?
    public var genres: [String]?
    public var fond: String?
    public var affiche: String?
    /// Identifiant YouTube.
    public var bandeAnnonce: String?
    public var note: Double?
    public init() {}
}

public struct EpisodeFiche: Codable, Sendable, Equatable {
    public var flux: String
    public var ext: String?
    public var saison: Int
    public var numero: Int
    public var titre: String?
    public var resume: String?
    public var image: String?
    public var duree: Double?
}

public struct Programme: Codable, Sendable, Hashable {
    public var debut: Date
    public var fin: Date
    public var titre: String
    public var resume: String?
    /// Heure de début telle que le serveur l’écrit, pour revoir un programme passé.
    public var rejeu: String?
    public init(debut: Date, fin: Date, titre: String, resume: String? = nil, rejeu: String? = nil) {
        (self.debut, self.fin, self.titre, self.resume, self.rejeu) = (debut, fin, titre, resume, rejeu)
    }
    public var duree: TimeInterval { fin.timeIntervalSince(debut) }
}

public struct ClientXtream: Sendable {
    let serveur: String, utilisateur: String, motDePasse: String
    let reseau: Reseau

    public init?(_ acces: Acces, reseau: Reseau = Reseau()) {
        guard case let .xtream(s, u, p) = acces else { return nil }
        (serveur, utilisateur, motDePasse, self.reseau) = (s, u, p, reseau)
    }

    private func demander(_ action: String? = nil, _ plus: String = "", delai: TimeInterval = 20) async throws -> Any {
        try await reseau.json("\(serveur)/player_api.php?username=\(utilisateur.encode)&password=\(motDePasse.encode)\(action.map { "&action=\($0)" } ?? "")\(plus)", delai: delai)
    }

    public func connecter() async throws -> Compte {
        let u = objet(objet(try await demander())["user_info"])
        if u.isEmpty { throw ErreurSource.illisible }
        if nombre(u["auth"]) == 0 { throw ErreurSource.identifiants }
        let fin = positif(u["exp_date"]).map { Date(timeIntervalSince1970: $0) }
        let statut = (texte(u["status"]) ?? "Active").lowercased()
        if statut == "expired" || fin.map({ $0 < Date() }) == true { throw ErreurSource.expire }
        if statut == "banned" || statut == "disabled" { throw ErreurSource.refuse }
        let formats = (u["allowed_output_formats"] as? [Any])?.compactMap(texte) ?? []
        return Compte(fin: fin, connexions: positif(u["max_connections"]).flatMap { entier($0) }, hls: formats.isEmpty || formats.contains("m3u8"))
    }

    /// Télécharge les trois catalogues. Une liste en panne n’empêche pas les autres d’arriver.
    func telecharger(avancer: @Sendable (Genre) -> Void = { _ in }) async throws -> Brut {
        var brut = Brut()
        var panne: Error?
        func lire(_ action: String, _ genre: Genre) async throws -> [Objet] {
            do { return liste(try await demander(action, delai: 90)) }
            catch let e as CancellationError { throw e }
            catch {
                panne = panne ?? error
                if !brut.manques.contains(genre) { brut.manques.append(genre) }
                return []
            }
        }
        func categories(_ action: String, _ genre: Genre) async throws {
            for c in try await lire(action, genre) {
                if let cle = texte(c["category_id"]), let nom = texte(c["category_name"]) { brut.categories.append((genre, cle, nom)) }
            }
        }
        func cles(_ x: Objet) -> [String] {
            var l: [String] = []
            for c in [texte(x["category_id"])] + ((x["category_ids"] as? [Any])?.map(texte) ?? []) { if let c, !l.contains(c) { l.append(c) } }
            return l
        }
        func adulte(_ x: Objet) -> Bool { nombre(x["is_adult"]) == 1 }

        avancer(.direct)
        try await categories("get_live_categories", .direct)
        for x in try await lire("get_live_streams", .direct) {
            guard let flux = texte(x["stream_id"]), let nom = texte(x["name"]) else { continue }
            let rejeu = (nombre(x["tv_archive"]) ?? 0) != 0 ? positif(x["tv_archive_duration"]).flatMap { entier($0) } : nil
            brut.chaines.append(ChaineBrute(nom: nom, logo: image(x["stream_icon"]), epg: texte(x["epg_channel_id"]), rejeu: rejeu, categories: cles(x), adulte: adulte(x), acces: AccesFlux(flux: flux)))
        }

        avancer(.films)
        try await categories("get_vod_categories", .films)
        for x in try await lire("get_vod_streams", .films) {
            guard let flux = texte(x["stream_id"]), let nom = texte(x["name"]) ?? texte(x["title"]) else { continue }
            brut.films.append(OeuvreBrute(nom: nom, annee: annee(x["year"]), affiche: image(x["stream_icon"]), note: noteSur10(x["rating"]), ajout: nombre(x["added"]) ?? 0, categories: cles(x), tmdb: tmdb(x), adulte: adulte(x), acces: AccesFlux(flux: flux, ext: texte(x["container_extension"])?.lowercased())))
        }

        avancer(.series)
        try await categories("get_series_categories", .series)
        for x in try await lire("get_series", .series) {
            guard let flux = texte(x["series_id"]), let nom = texte(x["name"]) ?? texte(x["title"]) else { continue }
            let sortie = ["year", "releaseDate", "release_date"].lazy.compactMap { annee(x[$0]) }.first
            brut.series.append(OeuvreBrute(nom: nom, annee: sortie, affiche: image(x["cover"]), note: noteSur10(x["rating"]), ajout: nombre(x["last_modified"]) ?? 0, categories: cles(x), tmdb: tmdb(x), adulte: adulte(x), acces: AccesFlux(flux: flux), fond: premiereImage(x["backdrop_path"]), resume: texte(x["plot"]), genres: genres(x["genre"])))
        }
        if brut.vide { throw panne ?? ErreurSource.vide }
        return brut
    }

    // MARK: Fiches

    public func ficheFilm(_ flux: String) async throws -> Fiche {
        lireFiche(objet(objet(try await demander("get_vod_info", "&vod_id=\(flux.encode)"))["info"]))
    }

    public func ficheSerie(_ flux: String) async throws -> (fiche: Fiche, episodes: [EpisodeFiche]) {
        let r = objet(try await demander("get_series_info", "&series_id=\(flux.encode)", delai: 40))
        let infos = objet(r["info"])
        let serie = lireTitre(texte(infos["name"]) ?? "").titre
        // « episodes » est tantôt un objet { "1": […] }, tantôt un tableau de tableaux.
        let groupes: [(Int, Any)] = (r["episodes"] as? [Any])?.enumerated().map { ($0.offset + 1, $0.element) }
            ?? objet(r["episodes"]).map { (Int($0.key) ?? 1, $0.value) }.sorted { $0.0 < $1.0 }
        var episodes: [EpisodeFiche] = []
        for (saison, contenu) in groupes {
            for e in liste(contenu) {
                guard let id = texte(e["id"]) else { continue }
                let i = objet(e["info"])
                episodes.append(EpisodeFiche(flux: id, ext: texte(e["container_extension"])?.lowercased(), saison: entier(e["season"]) ?? saison, numero: entier(e["episode_num"]) ?? episodes.count + 1, titre: titreEpisode(texte(e["title"]), serie), resume: texte(i["plot"]), image: image(i["movie_image"]) ?? image(i["cover_big"]), duree: duree(i)))
            }
        }
        return (lireFiche(infos), trierStable(episodes) { ($0.saison, $0.numero) < ($1.saison, $1.numero) })
    }

    // MARK: Guide TV

    /// Programme en cours et suivants.
    public func guideCourt(_ flux: String, combien: Int = 40) async throws -> [Programme] {
        lireProgrammes(try await demander("get_short_epg", "&stream_id=\(flux.encode)&limit=\(combien)", delai: 15))
    }

    /// Tout ce que le serveur garde pour une chaîne, passé compris : c’est là que se trouvent les programmes à revoir.
    public func guideComplet(_ flux: String) async throws -> [Programme] {
        lireProgrammes(try await demander("get_simple_data_table", "&stream_id=\(flux.encode)"))
    }

    /// Le guide de toutes les chaînes, en un seul fichier.
    public var adresseGuide: String { "\(serveur)/xmltv.php?username=\(utilisateur.encode)&password=\(motDePasse.encode)" }
}

private func duree(_ i: Objet) -> Double? {
    if let s = positif(i["duration_secs"]) { return s }
    if let m = horloge.premier(texte(i["duration"]) ?? "") {
        let t = [m[1], m[2], m[3]].reduce(0.0) { $0 * 60 + (Double($1 ?? "") ?? 0) }
        return t > 0 ? t : nil
    }
    return (positif(i["episode_run_time"]) ?? positif(i["runtime"])).map { $0 * 60 }
}

private func lireFiche(_ i: Objet) -> Fiche {
    var f = Fiche()
    f.resume = texte(i["plot"]) ?? texte(i["description"])
    f.duree = duree(i)
    f.realisation = texte(i["director"])
    f.avec = texte(i["cast"]) ?? texte(i["actors"])
    f.genres = genres(i["genre"])
    f.fond = premiereImage(i["backdrop_path"])
    f.affiche = image(i["movie_image"]) ?? image(i["cover_big"]) ?? image(i["cover"])
    f.bandeAnnonce = texte(i["youtube_trailer"]).flatMap { videoYoutube.premier($0)?[1] ?? (cleYoutube.correspond($0) ? $0 : nil) }
    f.note = noteSur10(i["rating"])
    return f
}

private let avantEpisode = Motif(#"^.*?\bS\d{1,2}[\s._:\-]*E\d{1,4}\b[\s._:|–—\-]*"#, sansCasse: true)
private let motEpisode = Motif(#"^(?:[ée]p(?:isode)?\.?)\s*\d+[\s._:|–—\-]*"#, sansCasse: true)
private let queDesChiffres = Motif(#"^\d+$"#)

/// « FR - Les Marées (2026) - S01E01 - Le retour » → « Le retour » ; rien quand il ne reste que le numéro.
private func titreEpisode(_ brut: String?, _ serie: String) -> String? {
    guard let brut else { return nil }
    let reste = motEpisode.remplacer(avantEpisode.remplacer(brut, par: ""), par: "")
    let propre = reste == brut ? lireTitre(brut).titre : reste.rogne
    let p = plat(propre)
    return p.isEmpty || p == plat(serie) || queDesChiffres.correspond(propre) ? nil : propre
}

/// Caractères qu’aucun titre ne contient : leur présence prouve que le texte n’était pas encodé.
private let illisible = Motif(#"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f\ufffd]"#)

/// Titres et résumés arrivent en base64, mais certains serveurs n’encodent rien : « News » doit rester « News ».
func base64(_ x: Any?) -> String? {
    guard let s = texte(x) else { return nil }
    let serre = s.filter { !$0.isWhitespace && $0 != "=" }
    guard serre.count % 4 != 1, let octets = Data(base64Encoded: serre + String(repeating: "=", count: (4 - serre.count % 4) % 4)) else { return s }
    var lu = String(data: octets, encoding: .utf8)
    if lu == nil {
        if s.utf16.count < 16 { return s }
        lu = String(data: octets, encoding: .isoLatin1) // vieux serveurs
    }
    guard let lu, !illisible.correspond(lu) else { return s }
    return lu.rogne.isEmpty ? nil : lu.rogne
}

private func lireProgrammes(_ reponse: Any) -> [Programme] {
    liste(objet(reponse)["epg_listings"]).compactMap { p -> Programme? in
        guard let debut = positif(p["start_timestamp"]), let fin = positif(p["stop_timestamp"]), fin > debut, let titre = base64(p["title"]) else { return nil }
        return Programme(debut: Date(timeIntervalSince1970: debut), fin: Date(timeIntervalSince1970: fin), titre: titre, resume: base64(p["description"]), rejeu: (nombre(p["has_archive"]) ?? 0) != 0 ? texte(p["start"]) : nil)
    }.sorted { $0.debut < $1.debut }
}
