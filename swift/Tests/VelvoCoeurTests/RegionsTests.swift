import Foundation
import Testing
@testable import VelvoCoeur

/// Un fournisseur mondial aux noms inventés, de la forme la plus courante : « EU | FRANCE CINEMA », « AR | MOROCCO », « [FR] ACTION ».
func fournisseurMondial() throws -> Catalogue {
    var b = Brut()
    let themes = ["GENERALE", "CINEMA", "SPORTS", "KIDS"]
    let pays = ["ALBANIA", "FRANCE", "UK", "SPAIN", "GERMANY", "ITALY"]
    var noms: [(Genre, String)] = [(.direct, "VIP | UEFA PPV"), (.direct, "VIP | RUGBY PPV")]
    noms += pays.flatMap { p in themes.map { (Genre.direct, "EU | \(p) \($0)") } }
    noms += ["AR | MOROCCO", "AR | EGYPT", "AF | SENEGAL", "XXX | FOR ADULTS"].map { (Genre.direct, $0) }
    noms += ["[EN] ACTION", "[FR] ACTION", "[FR] DRAME", "[FR] COMEDIE"].map { (Genre.films, $0) }
    for (i, (g, nom)) in noms.enumerated() {
        b.categories.append((genre: g, cle: "\(i)", nom: nom))
        for n in 0..<(nom.contains("FRANCE CINEMA") ? 5 : 3) {
            if g == .direct { b.chaines.append(.init(nom: "Chaîne \(i) \(n)", logo: "http://x/\(i)-\(n).png", categories: ["\(i)"], acces: AccesFlux(flux: "\(i)\(n)"))) }
            else { b.films.append(.init(nom: "Film \(i) \(n)", affiche: "http://x/f\(i)-\(n).jpg", ajout: Double(i * 10 + n), categories: ["\(i)"], acces: AccesFlux(flux: "\(i)\(n)"))) }
        }
    }
    return try construireCatalogue(b, source: "s")
}

@Test func laGrandeListeSuitLOrdreDuFournisseurEtGardeSesPrefixes() throws {
    let r = try fournisseurMondial().regions(.direct)
    #expect(r.map(\.nom) == ["VIP", "EU", "AR", "AF"])
    let eu = try #require(r.first { $0.nom == "EU" })
    #expect(eu.rayons.map(\.nom) == ["Albania", "France", "UK", "Spain", "Germany", "Italy"])
    #expect(eu.rayons[1].categories.map(\.court) == ["Generale", "Cinéma", "Sports", "Kids"])
    #expect(eu.rayons[1].rayon.titre == "EU France" && eu.rayons[1].rayon.nombre == 14)
    #expect(r[0].rayons.count == 1 && r[0].rayons[0].nom == "VIP" && r[0].rayons[0].categories.count == 2)
}

@Test func lePaysOuvertDOfficeSuitLIPhonePuisLeChoix() throws {
    let r = try fournisseurMondial().regions(.direct)
    #expect(r.maison(choisi: nil, region: "FR", langue: "fr")?.rayon.titre == "EU France")
    #expect(r.maison(choisi: nil, region: "GB", langue: "en")?.rayon.titre == "EU UK")
    #expect(r.maison(choisi: "AR|", region: "FR", langue: "fr")?.nom == "AR")
    #expect(r.maison(choisi: "disparu", region: "FR", langue: "fr")?.rayon.titre == "EU France")
    #expect(r.maison(choisi: nil, region: "ZZ", langue: nil)?.nom == "VIP")
    #expect([Region]().maison(choisi: nil, region: "FR", langue: "fr") == nil)
}

/// « Garder uniquement EU et AR » : tout le reste s’en va, sauf ce que l’on a mis de côté soi-même. Les films ont leur propre choix.
@Test func neGarderQueQuelquesPrefixes() throws {
    let c = try fournisseurMondial()
    let ecartes: [Genre: Set<String>] = [.direct: ["VIP", "AF"]]
    let f = c.filtre(ecartes: ecartes)
    #expect(f.regions(.direct).map(\.nom) == ["EU", "AR"])
    #expect(f.chaines.count == 80 && f.films.count == c.films.count)
    #expect(f.regions(.direct).maison(choisi: "AF|", region: "FR", langue: "fr")?.rayon.titre == "EU France")
    // Une chaîne aimée reste, sans ramener son groupe.
    let aimee = try #require(c.chaines.first { $0.categories.contains { $0.contains("VIP|") } })
    #expect(!f.chaines.contains { $0.id == aimee.id })
    let avec = c.filtre(ecartes: ecartes, toujours: [aimee.id])
    #expect(avec.chaines.count == 81 && avec.chaines.contains { $0.id == aimee.id })
    #expect(avec.regions(.direct).map(\.nom) == ["EU", "AR"])
}

/// Aucun réglage ne ramène ce qui est réservé aux adultes, pas même une chaîne aimée autrefois.
@Test func rienPourLesAdultesNeSeMontre() throws {
    let c = try fournisseurMondial()
    let reservee = try #require(c.chaines.first { $0.adulte })
    #expect(!c.regions(.direct).rayons.contains { $0.categories.contains { $0.adulte } })
    let f = c.filtre(toujours: [reservee.id])
    #expect(!f.chaines.contains { $0.adulte } && !f.categories.contains { $0.adulte })
    #expect(f.chaines.count == c.chaines.count - 3 && f.films.count == c.films.count)
    #expect(Etalage(f).chaine(reservee.id) == nil)
}

/// Le fournisseur a renommé les préfixes que l’on gardait : mieux vaut tout montrer qu’une page vide.
@Test func unGenreNeSeVideJamaisEntierement() throws {
    let f = try fournisseurMondial().filtre(ecartes: [.direct: ["VIP", "EU", "AR", "AF"], .films: ["EN"]])
    #expect(f.regions(.direct).map(\.nom) == ["VIP", "EU", "AR", "AF"])
    #expect(f.regions(.films).map(\.nom) == ["FR"])
}

@Test func chaquePrefixeSeReconnaitAvantDeLeChoisir() throws {
    let c = try fournisseurMondial()
    let l = c.prefixes(.direct, region: "FR", langue: "fr")
    #expect(l.map(\.nom) == ["VIP", "EU", "AR", "AF"])
    #expect(l.map(\.nombre) == [6, 74, 6, 3])
    // Le pays de l’iPhone d’abord : on voit que la France se trouve dans « EU ».
    #expect(l[1].exemples == ["France", "Albania", "UK", "Spain", "Germany", "Italy"])
    #expect(c.prefixes(.direct, region: "ES", langue: "es")[1].exemples.first == "Spain")
    #expect(l[2].exemples == ["Morocco", "Egypt"])
    let france = try #require(c.chaines.first { $0.categories.contains { $0.contains("france") } })
    #expect(l[1].images.first == france.logo && Set(l[1].images).count == 6)
    #expect(l[3].images.count == 1)
    #expect(c.prefixes(.films, region: "FR", langue: "fr").map(\.nombre) == [3, 9])
    #expect(c.prefixes(.series, region: "FR", langue: "fr").isEmpty)
}

@Test func laRechercheComprendLePaysDansLaLangueDeLIPhone() throws {
    let l = try fournisseurMondial().categories.filter { $0.genre == .direct }
    let ch = ChercheurDeCategories(langue: Locale(identifier: "fr_FR"))
    func noms(_ s: String) -> [String] { ch.chercher(s, dans: l).map { "\($0.prefixe ?? "") \($0.nomRayon) \($0.court)".replacingOccurrences(of: "  ", with: " ") } }
    #expect(noms("maroc") == ["AR Morocco"])
    #expect(noms("Égypte") == ["AR Egypt"])
    #expect(noms("angleterre").allSatisfy { $0.hasPrefix("EU UK") } && noms("angleterre").count == 4)
    #expect(noms("allemagne sport") == ["EU Germany Sports"])
    #expect(noms("france").count == 4)
    #expect(noms("etats unis").isEmpty)
    #expect(noms("  ").isEmpty)
}

@Test func laRechercheMetLePaysDeLUtilisateurDevant() throws {
    let c = try fournisseurMondial()
    let france = try #require(Etalage(c).rayon(.direct, "EU|france"))
    let chez = Set(france.categories.map(\.id))
    let l = c.chercher("chaine", limite: 20, chez: chez).chaines
    #expect(l.count == 20)
    #expect(l.prefix(14).allSatisfy { !chez.isDisjoint(with: $0.categories) })
    #expect(l.dropFirst(14).allSatisfy { chez.isDisjoint(with: $0.categories) })
    // Une meilleure correspondance l’emporte sur le pays.
    let ailleurs = try #require(c.chaines.first { chez.isDisjoint(with: $0.categories) })
    #expect(c.chercher(ailleurs.nom, chez: chez).chaines.first?.id == ailleurs.id)
}

@Test func lesImagesDUnPaysSontDifferentes() throws {
    let e = Etalage(try fournisseurMondial())
    let france = try #require(e.rayon(.direct, "EU|france"))
    let logos = france.categories.compactMap { e.images($0.id).first }
    #expect(logos.count == 4 && Set(logos).count == 4)
    // Trois à montrer, et de quoi remplacer celles qui manqueraient ; jamais deux fois la même.
    let duPays = e.images(.direct, rayon: "EU|france")
    #expect((3...6).contains(duPays.count) && Set(duPays).count == duPays.count)
    for k in france.categories { #expect(Set(e.images(k.id)).count == e.images(k.id).count) }
    #expect(e.images("inconnue").isEmpty)
}

@Test func lEtalageRetrouveLeContenuDeChaqueCategorie() throws {
    let e = Etalage(try fournisseurMondial())
    let france = try #require(e.rayon(.direct, "EU|france"))
    let cinema = try #require(france.categories.first { $0.court == "Cinéma" })
    #expect(e.chaines(categorie: cinema.id).count == 5 && cinema.nombre == 5)
    #expect(e.chaines(france).count == 14)
    let fr = try #require(e.rayon(.films, "FR|"))
    #expect(e.oeuvres(.films, fr).count == 9)
    #expect(e.oeuvres(.films, fr, limite: 2).map(\.ajout) == e.catalogue.films.filter { $0.categories.contains { $0.contains("FR|") } }.prefix(2).map(\.ajout))
    #expect(e.catalogue.films.map(\.ajout) == e.catalogue.films.map(\.ajout).sorted(by: >))
    let c = try #require(e.catalogue.chaines.last)
    #expect(e.chaine(c.id) == c && e.chaine("rien") == nil)
}

@Test func lesTitresProchesRestentDansLePaysDuFilm() throws {
    let c = try fournisseurMondial()
    let action = try #require(c.categories.first { $0.prefixe == "FR" && $0.court == "Action" })
    let film = try #require(c.films.first { $0.categories.contains(action.id) })
    let r = proches(de: film, dans: c.films, categories: c.categories.filter { $0.genre == .films })
    #expect(r.memeGenre && r.titres.count == 2)
    #expect(r.titres.allSatisfy { $0.id != film.id && $0.categories.contains(action.id) })
    // Son genre vient de sa fiche : il élargit la recherche, toujours dans le même pays.
    let aussi = proches(de: film, dans: c.films, categories: c.categories.filter { $0.genre == .films }, genres: ["Drame"])
    #expect(aussi.titres.count == 5 && aussi.titres.allSatisfy { x in x.categories.allSatisfy { $0.contains("FR|") } })
}

@Test func leCatalogueRevientIntactDeLIPhone() throws {
    let c = try fournisseurMondial()
    let dossier = FileManager.default.temporaryDirectory.appending(path: "velvo-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: dossier) }
    #expect(relire(dossier) == nil)
    try garder(c, dans: dossier)
    try garder(c, dans: dossier) // une seconde fois par-dessus
    let r = try #require(relire(dossier))
    #expect(r.chaines == c.chaines && r.films == c.films && r.series == c.series && r.categories == c.categories && r.date == c.date)
    try FileManager.default.removeItem(at: dossier.appending(path: "films-0.json"))
    #expect(relire(dossier) == nil, "un catalogue abîmé doit être redemandé")
}

@Test func unGrosCatalogueResteRapide() throws {
    var b = Brut()
    for i in 0..<400 { b.categories.append((genre: .films, cle: "\(i)", nom: "EU | PAYS\(i / 10) THEME \(i % 10)")) }
    for i in 0..<60_000 { b.films.append(.init(nom: "Un film numéro \(i) (\(1980 + i % 45))", affiche: "http://x/\(i).jpg", ajout: Double(i * 7 % 60_000), categories: ["\(i % 400)"], acces: AccesFlux(flux: "\(i)", ext: "mkv"))) }
    let c = try construireCatalogue(b, source: "s")
    let dossier = FileManager.default.temporaryDirectory.appending(path: "velvo-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: dossier) }
    let h = ContinuousClock()
    let etalage = h.measure { _ = Etalage(c) }
    let ecrit = try h.measure { try garder(c, dans: dossier) }
    let lu = h.measure { #expect(relire(dossier)?.films.count == c.films.count) }
    print("MESURE 60 000 films : étalage \(etalage), écriture \(ecrit), relecture \(lu)")
}
