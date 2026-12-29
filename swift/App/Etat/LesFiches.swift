import Foundation
import VelvoCoeur

struct FicheComplete: Equatable {
    var fiche = Fiche()
    var acteurs: [Acteur] = []
    var saga: FicheTmdb.Saga?
    var episodes: [Episode] = []
    var tmdb: String?
    /// Le serveur n’a pas répondu : la fiche sera redemandée à la prochaine ouverture.
    var panne = false
}

/// Fiches des films et des séries, chez le fournisseur puis chez TMDB.
@Observable final class LesFiches {
    /// « films:id », « series:id »
    private(set) var lues: [String: FicheComplete] = [:]
    private(set) var sagas: [Int: [Oeuvre]] = [:]
    var cleTmdb: String? = Coffre.lire("tmdb").flatMap { String(data: $0, encoding: .utf8) } {
        didSet {
            Coffre.ecrire("tmdb", cleTmdb.map { Data($0.utf8) })
            (lues, sagas) = ([:], [:])
        }
    }
    @ObservationIgnored private unowned let modele: Modele
    @ObservationIgnored private var enRoute: [String: Task<FicheComplete, Never>] = [:]

    init(_ m: Modele) { modele = m }

    subscript(_ g: Genre, _ o: Oeuvre) -> FicheComplete? { lues["\(g.rawValue):\(o.id)"] }

    @discardableResult func charger(_ g: Genre, _ o: Oeuvre) async -> FicheComplete {
        let cle = "\(g.rawValue):\(o.id)"
        if let f = lues[cle], !f.panne { return f }
        if let t = enRoute[cle] { return await t.value }
        let t = Task { await g == .films ? film(o) : serie(o) }
        enRoute[cle] = t
        let f = await t.value
        (lues[cle], enRoute[cle]) = (f, nil)
        return f
    }

    private func client(_ v: Version) -> ClientXtream? { modele.sources.first { $0.id == v.source }.flatMap { ClientXtream($0.acces) } }

    private func film(_ o: Oeuvre) async -> FicheComplete {
        async let t = tmdb(film: true, o)
        var f = FicheComplete()
        // La meilleure version n’a pas toujours de fiche : on regarde les suivantes.
        for v in o.versions.prefix(4) {
            guard let flux = v.flux, let c = client(v) else { continue }
            do { f.fiche = try await c.ficheFilm(flux).completee(par: f.fiche) } catch { f.panne = true }
            if f.fiche.resume != nil, f.fiche.fond != nil { break }
        }
        if f.fiche.resume != nil { f.panne = false }
        return completer(f, o, await t)
    }

    private func serie(_ o: Oeuvre) async -> FicheComplete {
        async let t = tmdb(film: false, o)
        var f = FicheComplete()
        var listes: [(version: Version, episodes: [EpisodeFiche])] = []
        for v in o.versions.prefix(4) {
            guard let flux = v.flux, let c = client(v) else { continue }
            do {
                let r = try await c.ficheSerie(flux)
                f.fiche = r.fiche.completee(par: f.fiche)
                listes.append((v, r.episodes))
            } catch { f.panne = true }
        }
        f.episodes = reunirEpisodes(o.episodes ?? [], listes)
        if !f.episodes.isEmpty { f.panne = false }
        return completer(f, o, await t)
    }

    private func completer(_ f: FicheComplete, _ o: Oeuvre, _ t: FicheTmdb?) -> FicheComplete {
        var f = f
        var propre = Fiche()
        (propre.resume, propre.genres, propre.fond) = (o.resume, o.genres, o.fond)
        f.fiche = propre.completee(par: f.fiche).completee(par: t?.fiche)
        (f.acteurs, f.saga, f.tmdb) = (t?.acteurs ?? [], t?.saga, t?.tmdb)
        return f
    }

    /// Un titre pour adultes n’est jamais envoyé à TMDB.
    private func tmdb(film: Bool, _ o: Oeuvre) async -> FicheTmdb? {
        guard let cleTmdb, !o.adulte else { return nil }
        let api = Tmdb(cle: cleTmdb)
        var id = o.tmdb
        if id == nil { id = try? await api.trouver(film: film, titre: o.titre, annee: o.annee) }
        guard let id else { return nil }
        return try? await api.fiche(film: film, id)
    }

    /// Les autres films de la saga présents au catalogue.
    func chargerSaga(_ s: FicheTmdb.Saga) async {
        guard let cleTmdb, sagas[s.id] == nil, let l = try? await Tmdb(cle: cleTmdb).saga(s.id) else { return }
        sagas[s.id] = reunirSaga(l, dans: modele.etalage.catalogue.films)
    }

    /// Titres, images et résumés français des épisodes d’une saison.
    func chargerSaison(_ o: Oeuvre, _ saison: Int) async {
        let cle = "\(Genre.series.rawValue):\(o.id)"
        guard let cleTmdb, let f = lues[cle], let id = f.tmdb, let l = try? await Tmdb(cle: cleTmdb).saison(id, saison) else { return }
        let par = Dictionary(l.map { ($0.numero, $0) }) { a, _ in a }
        lues[cle]?.episodes = f.episodes.map { e in
            guard e.saison == saison, let t = par[e.numero] else { return e }
            var e = e
            (e.titre, e.resume, e.image, e.duree) = (t.titre ?? e.titre, t.resume ?? e.resume, t.image ?? e.image, e.duree ?? t.duree)
            return e
        }
    }
}
