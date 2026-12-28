import Foundation

// Fiches de TMDB : grandes images, acteurs, sagas et résumés en français.

public struct Acteur: Codable, Sendable, Equatable, Identifiable {
    public var id: Int
    public var nom: String
    public var role: String?
    public var photo: String?
}
public struct OeuvreSaga: Codable, Sendable, Equatable {
    public var tmdb: String
    public var titre: String
    public var annee: Int?
}
public struct FicheTmdb: Codable, Sendable, Equatable {
    public struct Saga: Codable, Sendable, Equatable { public var id: Int; public var nom: String }
    public var tmdb: String
    public var fiche = Fiche()
    public var acteurs: [Acteur] = []
    public var saga: Saga?
}
public struct EpisodeTmdb: Codable, Sendable, Equatable {
    public var numero: Int
    public var titre: String?
    public var resume: String?
    public var image: String?
    public var duree: Double?
}

private typealias Objet = [String: Any]
private func liste(_ x: Any?) -> [Objet] { x as? [Objet] ?? [] }
private func texte(_ x: Any?) -> String? { (x as? String).map(\.rogne).flatMap { $0.isEmpty ? nil : $0 } }
private func positif(_ x: Any?) -> Double? { (x as? NSNumber)?.doubleValue.nonNul }
private func image(_ x: Any?) -> String? { texte(x).flatMap { $0.hasPrefix("/") ? "https://image.tmdb.org/t/p/original\($0)" : nil } }
private func annee(_ x: Any?) -> Int? { texte(x).flatMap { Int($0.prefix(4)) } }
private extension Double { var nonNul: Double? { self > 0 ? self : nil } }

private let formeCle = Motif(#"^(?:[0-9a-f]{32}|eyJ[\w-]+\.[\w-]+\.[\w-]+)$"#, sansCasse: true)
private let finSaga = Motif(#"\s*[-–(]?\s*(?:la )?saga\)?$|\s*\(?collection\)?$"#, sansCasse: true)
private let sansTitre = Motif(#"^[ée]pisode \d+$"#, sansCasse: true)

/// Une clé de 32 signes, ou un long jeton : TMDB donne les deux, et l’on peut copier l’un ou l’autre.
public func cleTmdbValable(_ cle: String) -> Bool { formeCle.correspond(cle) }

public struct Tmdb: Sendable {
    let cle: String
    let reseau: Reseau
    public init(cle: String, reseau: Reseau = Reseau()) { (self.cle, self.reseau) = (cle, reseau) }

    private func demander(_ chemin: String, _ plus: [String: String] = [:]) async throws -> Objet {
        let jeton = cle.hasPrefix("eyJ")
        var p = ["language": "fr-FR"].merging(plus) { $1 }
        if !jeton { p["api_key"] = cle }
        let suite = p.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.encode)" }.joined(separator: "&")
        return try await reseau.json("https://api.themoviedb.org/3/\(chemin)?\(suite)", delai: 8, entetes: jeton ? ["Authorization": "Bearer \(cle)"] : [:]) as? Objet ?? [:]
    }

    /// Faux si TMDB ne reconnaît pas la clé ; une panne du réseau, elle, est levée.
    public func verifier() async throws -> Bool {
        do { _ = try await demander("configuration"); return true } catch ErreurSource.refuse { return false }
    }

    /// Le bon titre, la bonne année ; dans le doute, rien : une fausse fiche est pire qu’une fiche vide.
    public func trouver(film: Bool, titre: String, annee an: Int?) async throws -> String? {
        try await Self.choisir(liste(demander("search/\(film ? "movie" : "tv")", ["query": titre, "include_adult": "false"])["results"]), titre: titre, annee: an)
    }

    static func choisir(_ resultats: [[String: Any]], titre: String, annee an: Int?) -> String? {
        let voulu = lireTitre(titre).cle
        var meilleur: (id: String, rang: Int)?
        for x in resultats {
            guard let id = positif(x["id"]) else { continue }
            let noms = ["title", "original_title", "name", "original_name"].compactMap { texte(x[$0]) }.map { lireTitre($0).cle }
            let sortie = annee(x["release_date"] ?? x["first_air_date"])
            let ecart = an.flatMap { a in sortie.map { abs(a - $0) } }
            let exact = noms.contains(voulu)
            let proche = !exact && ecart == 0 && noms.contains { $0.hasPrefix("\(voulu) ") || voulu.hasPrefix("\($0) ") }
            if !(exact || proche) || (ecart ?? 0) > 1 { continue }
            let rang = (exact ? 0 : 10) + (ecart ?? 2)
            if rang < meilleur?.rang ?? .max { meilleur = (String(Int(id)), rang) }
        }
        return meilleur?.id
    }

    public func fiche(film: Bool, _ id: String) async throws -> FicheTmdb {
        let equipe = film ? "credits" : "aggregate_credits"
        let r = try await demander("\(film ? "movie" : "tv")/\(id)", ["append_to_response": "\(equipe),videos", "include_video_language": "fr,en"])
        let credits = r[equipe] as? Objet ?? [:]
        let videos = liste((r["videos"] as? Objet)?["results"]).filter { texte($0["site"]) == "YouTube" && texte($0["type"]) == "Trailer" && texte($0["key"]) != nil }
        var f = FicheTmdb(tmdb: id)
        f.fiche.resume = texte(r["overview"])
        f.fiche.duree = positif(r["runtime"]).map { $0 * 60 }
        let auteurs = (film ? liste(credits["crew"]).filter { texte($0["job"]) == "Director" } : liste(r["created_by"])).compactMap { texte($0["name"]) }
        f.fiche.realisation = auteurs.isEmpty ? nil : auteurs.joined(separator: ", ")
        let genres = liste(r["genres"]).compactMap { texte($0["name"]) }
        f.fiche.genres = genres.isEmpty ? nil : genres
        f.fiche.fond = image(r["backdrop_path"])
        f.fiche.affiche = image(r["poster_path"])
        f.fiche.bandeAnnonce = texte((videos.first { texte($0["iso_639_1"]) == "fr" } ?? videos.first)?["key"])
        f.fiche.note = positif(r["vote_average"]).map { ($0 * 10).rounded() / 10 }
        f.acteurs = liste(credits["cast"]).prefix(16).compactMap { c in
            guard let nom = texte(c["name"]), let n = positif(c["id"]) else { return nil }
            return Acteur(id: Int(n), nom: nom, role: texte(c["character"]) ?? texte(liste(c["roles"]).first?["character"]), photo: image(c["profile_path"]))
        }
        if let s = r["belongs_to_collection"] as? Objet, let n = positif(s["id"]), let nom = texte(s["name"]) { f.saga = .init(id: Int(n), nom: finSaga.remplacer(nom, par: "")) }
        return f
    }

    /// Films d’une saga, dans l’ordre de sortie ; ceux qui ne sont pas encore datés ne comptent pas.
    public func saga(_ id: Int) async throws -> [OeuvreSaga] {
        try await liste(demander("collection/\(id)")["parts"])
            .compactMap { p -> (OeuvreSaga, String)? in
                guard let n = positif(p["id"]), let t = texte(p["title"]), let d = texte(p["release_date"]), let a = annee(d) else { return nil }
                return (OeuvreSaga(tmdb: String(Int(n)), titre: t, annee: a), d)
            }
            .sorted { $0.1 < $1.1 }.map(\.0)
    }

    public func saison(_ id: String, _ numero: Int) async throws -> [EpisodeTmdb] {
        try await liste(demander("tv/\(id)/season/\(numero)")["episodes"]).compactMap { e in
            guard let n = positif(e["episode_number"]) else { return nil }
            // Sans traduction, TMDB écrit « Épisode 4 » : autant ne rien dire.
            return EpisodeTmdb(numero: Int(n), titre: texte(e["name"]).flatMap { sansTitre.correspond($0) ? nil : $0 }, resume: texte(e["overview"]), image: image(e["still_path"]), duree: positif(e["runtime"]).map { $0 * 60 })
        }
    }
}

/// Les films d’une saga présents au catalogue, dans l’ordre de sortie ; un seul ne fait pas une saga.
public func reunirSaga(_ saga: [OeuvreSaga], dans films: [Oeuvre]) -> [Oeuvre] {
    let cles = Dictionary(saga.map { ($0.tmdb, lireTitre($0.titre).cle) }) { a, _ in a }
    let titres = Set(cles.values)
    let candidats = films.filter { f in f.tmdb.map { cles[$0] != nil } == true || titres.contains(f.cle) }
    var trouves: [Oeuvre] = []
    for p in saga {
        let f = candidats.first { $0.tmdb == p.tmdb } ?? candidats.first { f in f.tmdb == nil && f.cle == cles[p.tmdb] && (f.annee.map { abs($0 - (p.annee ?? 0)) <= 1 } ?? true) }
        if let f, !trouves.contains(where: { $0.id == f.id }) { trouves.append(f) }
    }
    return trouves.count > 1 ? trouves : []
}

extension Fiche {
    /// Ce que dit TMDB passe avant ce que dit le fournisseur ; ce qui manque à l’un vient de l’autre.
    public func completee(par t: Fiche?) -> Fiche {
        guard let t else { return self }
        var f = Fiche()
        f.resume = t.resume ?? resume
        f.duree = t.duree ?? duree
        f.realisation = t.realisation ?? realisation
        f.avec = t.avec ?? avec
        f.genres = t.genres ?? genres
        f.fond = t.fond ?? fond
        f.affiche = t.affiche ?? affiche
        f.bandeAnnonce = t.bandeAnnonce ?? bandeAnnonce
        f.note = t.note ?? note
        return f
    }
}

// MARK: - Images

private let imageTmdb = Motif(#"^(https?://[^/]*tmdb\.org/t/p/)[^/]+(/.+)$"#, sansCasse: true)
public enum Taille: String, Sendable { case vignette = "w300", affiche = "w500", fond = "w1280", plein = "original" }
/// Beaucoup de fournisseurs renvoient vers les images de TMDB, qui existent en plusieurs tailles.
public func aLaTaille(_ adresse: String, _ t: Taille) -> String {
    guard let m = imageTmdb.premier(adresse) else { return adresse }
    return "\(m[1] ?? "")\(t.rawValue)\(m[2] ?? "")"
}

// MARK: - Épisodes d’une série

public struct Episode: Sendable, Equatable, Identifiable, Numerote {
    public var saison: Int
    public var numero: Int
    public var titre: String?
    public var resume: String?
    public var image: String?
    public var duree: Double?
    public var versions: [Version]
    public var id: String { "\(saison):\(numero)" }
}

/// Réunit les épisodes des différentes copies d’une série.
public func reunirEpisodes(_ liste: [EpisodeListe], _ fiches: [(version: Version, episodes: [EpisodeFiche])]) -> [Episode] {
    var par: [String: Episode] = [:]
    func ajouter(_ e: Episode) {
        guard var deja = par[e.id] else { par[e.id] = e; return }
        deja.titre = deja.titre ?? e.titre
        deja.resume = deja.resume ?? e.resume
        deja.image = deja.image ?? e.image
        deja.duree = deja.duree ?? e.duree
        deja.versions += e.versions
        par[e.id] = deja
    }
    for e in liste { ajouter(Episode(saison: e.saison, numero: e.numero, titre: e.titre, image: e.image, versions: [e.version])) }
    for f in fiches {
        for e in f.episodes {
            var v = f.version
            (v.flux, v.ext) = (e.flux, e.ext)
            ajouter(Episode(saison: e.saison, numero: e.numero, titre: e.titre, resume: e.resume, image: e.image, duree: e.duree, versions: [v]))
        }
    }
    return par.values.map { e in
        var e = e
        e.versions = trierStable(e.versions, avant)
        return e
    }.sorted { ($0.saison, $0.numero) < ($1.saison, $1.numero) }
}
