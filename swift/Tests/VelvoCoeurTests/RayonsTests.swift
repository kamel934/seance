import Foundation
import Testing
@testable import VelvoCoeur

/// Un fournisseur mondial, comme il en existe : des centaines de catégories, sans jamais de sigle de pays.
private func monde() -> [String] {
    let themes = ["GENERALE", "CINEMA", "SPORTS", "KIDS"]
    let pays = ["FRANCE", "SPAIN", "PORTUGAL", "GERMANY", "UK", "ITALY"]
    return pays.flatMap { p in themes.map { "EU | \(p) \($0)" } } + ["EU | MALTA", "EU |\u{a0}CYPRUS", "EU | SWEDEN", "EU | SWEDEN SPORT", "AR | MOROCCO", "AR | EGYPT", "VIP | UEFA PPV", "24/7 | FRENCH", "[FR] FILMS", "[FR] NETFLIX"]
}

@Test func unContinentTresFourniEstSubdiviseParPays() {
    let l = situerCategories(monde())
    #expect(l[1].prefixe == "EU" && l[1].nomRayon == "France" && l[1].court == "CINEMA" && l[1].complet == "FRANCE CINEMA")
    #expect(Set(l.prefix(4).map(\.rayon)).count == 1)
    #expect(l.first { $0.complet == "MALTA" }?.nomRayon == "Malta")
    #expect(l.first { $0.complet == "CYPRUS" }?.prefixe == "EU")
    let suede = l.filter { $0.nomRayon == "Sweden" }
    #expect(suede.map(\.court) == ["SWEDEN", "SPORT"])
    #expect(l.first { $0.nomRayon == "UK" } != nil)
}

@Test func unPrefixePeuFourniResteEntierEtTelQuEcrit() {
    let l = situerCategories(monde())
    let maroc = l.first { $0.complet == "MOROCCO" }
    #expect(maroc?.prefixe == "AR" && maroc?.nomRayon == "" && maroc?.court == "MOROCCO")
    #expect(l.first { $0.complet == "FRENCH" }?.prefixe == "24/7")
    #expect(l.last?.prefixe == "FR" && l.last?.court == "NETFLIX")
}

@Test(arguments: [("FR| SPORT", "FR", "SPORT"), ("|FR| SPORT", "FR", "SPORT"), ("[EN] MOVIES 4K", "EN", "MOVIES 4K"), ("US - NEWS", "US", "NEWS"), ("Films d’action", nil, "Films d’action"), ("Sci-Fi", nil, "Sci-Fi"), ("(TR) BELGESEL", "TR", "BELGESEL")] as [(String, String?, String)])
func lePrefixeSeLitDansToutesLesEcritures(brut: String, prefixe: String?, reste: String) {
    let r = separerPrefixe(brut)
    #expect(r.prefixe == prefixe && r.reste == reste)
}

private func catalogue() throws -> Catalogue {
    var b = Brut()
    b.categories = monde().enumerated().map { (genre: $1.hasPrefix("[") ? Genre.films : Genre.direct, cle: String($0), nom: $1) }
    for (i, k) in b.categories.enumerated() {
        if k.genre == .direct { b.chaines.append(.init(nom: "Sport 1", categories: [k.cle], acces: AccesFlux(flux: String(i)))) }
        else { b.films.append(.init(nom: "Film \(i)", categories: [k.cle], acces: AccesFlux(flux: String(i)))) }
    }
    return try construireCatalogue(b, source: "s")
}

@Test func lesChainesDeMemeNomDePaysDifferentsNeSontPasConfondues() throws {
    let c = try catalogue()
    let france = c.chaines.filter { x in x.categories.contains { $0.contains("france") } }
    #expect(france.count == 1 && france[0].versions.count == 4)
    #expect(c.chaines.count > 8)
}

@Test func choisirUnRayonNeVidePasLesAutresGenres() throws {
    let c = try catalogue()
    let r = c.rayons
    let france = try #require(r.first { $0.nom == "France" })
    #expect(france.titre == "EU France" && france.nombres[.direct] == 4)
    let f = c.filtre(rayons: [france.id], adultes: false)
    #expect(f.chaines.count == 1 && f.films.count == 2)
    #expect(f.categories.filter { $0.genre == .direct }.map(\.court) == ["Generale", "Cinéma", "Sports", "Kids"])
}

@Test func lesReglagesDeLIPhoneProposentLesBonsRayonsPartoutDansLeMonde() throws {
    let r = try catalogue().rayons
    #expect(r.proches(region: "FR", langue: "fr").map(\.titre) == ["EU France", "FR"])
    #expect(r.proches(region: "ES", langue: "es").map(\.titre) == ["EU Spain"])
    #expect(r.proches(region: "ZZ", langue: nil).isEmpty)
}
