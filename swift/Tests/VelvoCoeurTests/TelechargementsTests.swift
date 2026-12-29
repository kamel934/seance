import Foundation
import Testing
@testable import VelvoCoeur

@MainActor private final class FauxMagasin: Magasin {
    var fichiers: [String: Int64] = [:]
    var lances: [String] = []
    var attente: CheckedContinuation<Bool, any Error>?
    var place: Int64 = 100_000_000_000
    func lancer(_ f: String, _ c: Candidat, avancer: @escaping (Int64, Int64) -> Void) async throws -> Bool {
        lances.append(c.adresse)
        avancer(40, 100)
        return try await withCheckedThrowingContinuation { attente = $0 }
    }
    func finir(_ f: String, _ octets: Int64) { fichiers[f] = octets; attente?.resume(returning: true); attente = nil }
    func couper() { attente?.resume(throwing: URLError(.networkConnectionLost)); attente = nil }
    func pause(_ f: String) { attente?.resume(returning: false); attente = nil }
    func effacer(_ f: String) { fichiers[f] = nil; attente?.resume(returning: false); attente = nil }
    func taille(_ f: String) -> Int64 { fichiers[f] ?? 0 }
    func libre() -> Int64 { place }
}

private func version(_ ext: String, _ e: Etiquettes = Etiquettes()) -> Version { Version("s", AccesFlux(flux: "1", adresse: "http://secret/\(ext)", ext: ext), e) }
private func film(_ id: String) -> Media { Media(cle: "film:\(id)", genre: .film, titre: id, versions: [version("mkv")], repere: Repere(genre: .film, id: id, titre: id)) }
@MainActor private func laisser() async { for _ in 0..<30 { await Task.yield() } }

@MainActor private func ouvrir(_ m: FauxMagasin, _ gardes: [Telechargement] = [], reponse: @escaping (Candidat) -> Reponse = { _ in Reponse(code: 206, type: "video/mp4", taille: 100) }) -> FileTelechargements {
    FileTelechargements(gardes, .init(magasin: m, candidats: { t in [Candidat(adresse: "http://x/\(t.repere.id).mkv", ext: "mkv", entetes: [:], version: t.version)] }, sonder: { reponse($0) }, ecrire: { _ in }))
}

@MainActor @Test func unSeulTelechargementALaFois() async throws {
    let m = FauxMagasin(), file = ouvrir(m)
    file.ajouter(film("a"), version("mkv"), affiche: nil)
    file.ajouter(film("b"), version("mkv"), affiche: nil)
    await laisser()
    #expect(m.lances == ["http://x/a.mkv"] && file.liste.map(\.etat) == [.cours, .attente])
    #expect(file.liste[0].progression == 0.4)
    #expect(file.liste[0].version.adresse == nil && file.liste[0].version.flux == nil, "les codes ne se gardent pas")
    m.finir(file.liste[0].fichier, 100)
    await laisser()
    #expect(file.liste.map(\.etat) == [.fini, .cours] && m.lances.count == 2)
}

@MainActor @Test func unFichierTronqueEstUnEchecQuOnPeutReprendre() async {
    let m = FauxMagasin(), f = ouvrir(m)
    f.ajouter(film("a"), version("mkv"), affiche: nil)
    await laisser()
    m.finir(f.liste[0].fichier, 60)
    await laisser()
    #expect(f.liste[0].etat == .echec && f.liste[0].erreur == Refus.coupe)
    f.reprendre("film:a")
    await laisser()
    f.pause("film:a")
    await laisser()
    #expect(f.liste[0].etat == .pause)
    f.retirer("film:a")
    #expect(f.liste.isEmpty)
}

@MainActor @Test(arguments: [(403, nil, Refus.interdit), (200, "text/html", Refus.interdit), (404, nil, Refus.absent), (0, nil, Refus.muet)] as [(Int, String?, String)])
func leRefusEstExplique(code: Int, type: String?, attendu: String) async {
    let f = ouvrir(FauxMagasin()) { _ in Reponse(code: code, type: type) }
    f.ajouter(film("a"), version("mkv"), affiche: nil)
    await laisser()
    #expect(f.liste[0].etat == .echec && f.liste[0].erreur == attendu)
}

@MainActor @Test func sansPlaceRienNeCommence() async {
    let m = FauxMagasin()
    m.place = 400_000_000
    let f = ouvrir(m)
    f.ajouter(film("a"), version("mkv"), affiche: nil)
    await laisser()
    #expect(f.liste[0].erreur == Refus.place && m.lances.isEmpty)
}

@MainActor @Test func enRouvrantCeQuiEtaitEnRouteRepart() async {
    let m = FauxMagasin(), f = ouvrir(m)
    f.ajouter(film("a"), version("mkv"), affiche: nil)
    f.ajouter(film("b"), version("mkv"), affiche: nil)
    await laisser()
    m.finir(f.liste[0].fichier, 100)
    await laisser()
    // Le système a fini « b » pendant que l’appli était fermée, et « a » a disparu.
    let m2 = FauxMagasin()
    m2.fichiers = [f.liste[1].fichier: 100]
    let g = ouvrir(m2, f.liste)
    #expect(g.liste.map(\.etat) == [.echec, .fini] && g.liste[0].erreur == Refus.efface)
}

@Test func lEpisodeGardeSaitCeQuiVientApres() {
    func t(_ n: Int, _ e: Telechargement.Etat = .fini) -> Telechargement {
        let r = Repere(genre: .episode, id: "x", titre: "x", saison: 1, numero: n)
        return Telechargement(cle: r.cle, repere: r, version: version("mp4"), ext: "mp4", fichier: "f\(n)", etat: e, date: .now)
    }
    let tous = [t(3), t(1), t(2, .echec)]
    let m = mediaGarde(tous[1], parmi: tous, depart: 12)
    #expect(m.suivant?.numero == 3 && m.depart == 12 && m.genre == .episode)
    #expect(mediaGarde(tous[0], parmi: tous, depart: 0).suivant == nil)
}
