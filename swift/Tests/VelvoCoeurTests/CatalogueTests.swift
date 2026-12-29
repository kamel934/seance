import Foundation
import Testing
@testable import VelvoCoeur

/// Le faux fournisseur, lancé à côté des essais.
private let serveur = ProcessInfo.processInfo.environment["VELVO_SERVEUR"] ?? "http://127.0.0.1:8123"
private func acces(_ u: String = "demo", _ p: String = "secret") -> Acces { .xtream(serveur: serveur, utilisateur: u, motDePasse: p) }

private struct Resume: Decodable { var chaines: [String], films: [String], series: [String], categories: [String] }

/// Un catalogue en quelques lignes, pour le comparer à celui de la version TypeScript.
private func resumer(_ c: Catalogue) -> (chaines: [String], films: [String], series: [String], categories: [String]) {
    func v(_ l: [Version]) -> String { l.map { [$0.flux ?? "", $0.ext ?? "", $0.qualite?.rawValue ?? "", $0.langue?.rawValue ?? "", $0.pays ?? ""].joined(separator: "/") }.joined(separator: ",") }
    func o(_ x: Oeuvre) -> String { "\(x.id) | \(x.titre) | \(x.annee ?? 0) | \(x.adulte) | \(x.categories.joined(separator: ",")) | \(v(x.versions)) | \(x.episodes?.count ?? 0)" }
    return (
        c.chaines.map { "\($0.id) | \($0.nom) | \($0.numero) | \($0.epg ?? "") | \($0.rejeu ?? 0) | \($0.adulte) | \($0.categories.joined(separator: ",")) | \(v($0.versions))" },
        c.films.map(o), c.series.map(o),
        c.categories.map { "\($0.id) | \($0.nom) | \($0.nombre) | \($0.reunies) | \($0.adulte)" }
    )
}
private func verifier(_ c: Catalogue, _ nom: String) throws {
    let r = try reference(nom, Resume.self)
    let o = resumer(c)
    // Les catégories, elles, sont rangées autrement ici : voir `RayonsTests`.
    func sansCategories(_ l: [String], _ colonne: Int) -> [String] {
        l.map { x in
            var m = x.components(separatedBy: " | ")
            if m.count > colonne { m.remove(at: colonne) }
            return m.joined(separator: " | ")
        }
    }
    for (quoi, a, b) in [("chaînes", sansCategories(o.chaines, 6), sansCategories(r.chaines, 6)), ("films", sansCategories(o.films, 4), sansCategories(r.films, 4)), ("séries", sansCategories(o.series, 4), sansCategories(r.series, 4))] {
        #expect(a.count == b.count, "\(nom), \(quoi)")
        #expect(!b.isEmpty)
        let ecarts = zip(a, b).filter { $0 != $1 }.map { "obtenu \($0)\nvoulu  \($1)" }
        #expect(ecarts.isEmpty, "\(nom), \(quoi) : \(ecarts.count) écarts\n\(ecarts.prefix(8).joined(separator: "\n"))")
    }
}

@Test func leCompteXtreamDonneLeMemeCatalogue() async throws {
    try verifier(try await chargerSource(Source(id: "maison", nom: "Maison", acces: acces())), "xtream")
}

@Test func laListeM3uDonneLeMemeCatalogue() async throws {
    try verifier(try await chargerSource(Source(id: "maison", nom: "Maison", acces: .m3u(lien: "\(serveur)/liste.m3u", guide: nil))), "m3u")
}

@Test func uneListeImporteeSeRetrouveParSonNom() async throws {
    let dossier = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dossier) }
    let (d, _) = try await URLSession.shared.data(from: try #require(URL(string: "\(serveur)/liste.m3u")))
    try d.write(to: dossier.appending(path: "liste-1.m3u"))
    func source(_ garde: String) -> Source { Source(id: "maison", nom: "Maison", acces: .fichier(garde: garde, nom: "Ma liste.m3u", guide: nil)) }
    try verifier(try await chargerSource(source("liste-1.m3u"), dossier: dossier), "m3u")
    await #expect(throws: ErreurSource.fichier) { try await chargerSource(source("perdue.m3u"), dossier: dossier) }
    try Data("Bonjour, ceci n’est pas une liste.".utf8).write(to: dossier.appending(path: "liste-2.m3u"))
    await #expect(throws: ErreurSource.fichier) { try await chargerSource(source("liste-2.m3u"), dossier: dossier) }
}

@Test(arguments: [("demo", "faux", ErreurSource.identifiants), ("expire", "secret", .expire), ("bloque", "secret", .refuse)])
func uneConnexionRefuseeEstExpliquee(u: String, p: String, erreur: ErreurSource) async {
    await #expect(throws: erreur) { try await VelvoCoeur.verifier(acces(u, p)) }
}

@Test func uneAdresseSansServeurEstExpliquee() async {
    await #expect(throws: ErreurSource.injoignable) { try await VelvoCoeur.verifier(.xtream(serveur: "http://127.0.0.1:9", utilisateur: "a", motDePasse: "b")) }
    await #expect(throws: ErreurSource.illisible) { try await VelvoCoeur.verifier(.m3u(lien: "\(serveur)/images/c-une.webp", guide: nil)) }
}

@Test func unLienM3uDeFournisseurDevientUnCompteXtream() async throws {
    let (a, compte) = try await VelvoCoeur.verifier(.m3u(lien: "\(serveur)/get.php?username=demo&password=secret&type=m3u_plus", guide: nil))
    #expect(a == acces())
    #expect(compte?.connexions == 2 && compte?.hls == true)
}

@Test func leGuideSeLitMemeCompresse() async throws {
    let c = try await chargerSource(Source(id: "maison", nom: "Maison", acces: .m3u(lien: "\(serveur)/liste.m3u", guide: nil)))
    #expect(c.guides == ["\(serveur)/guide.xml.gz"])
    let t = Date()
    let guide = try await chargerGuide(c.guides, chaines: c.chaines, fenetre: t.addingTimeInterval(-3600)...t.addingTimeInterval(86_400))
    let une = try #require(c.chaines.first)
    #expect(guide[une.id]?.enCours(t) != nil)
    let client = try #require(ClientXtream(acces()))
    let x = try await chargerSource(Source(id: "x", nom: "X", acces: acces()))
    let court = try await client.guideCourt(try #require(x.chaines.first?.versions.first?.flux))
    #expect(court.first?.titre == guide[une.id]?.enCours(t)?.titre)
}

@Test func uneFicheDeSerieDonneSesEpisodesDansLOrdre() async throws {
    let c = try await chargerSource(Source(id: "maison", nom: "Maison", acces: acces()))
    let client = try #require(ClientXtream(acces()))
    let s = try #require(c.series.first)
    let (fiche, episodes) = try await client.ficheSerie(try #require(s.versions.first?.flux))
    #expect(fiche.resume != nil)
    #expect(episodes.count > 3)
    #expect(episodes.map { $0.saison * 1000 + $0.numero } == episodes.map { $0.saison * 1000 + $0.numero }.sorted())
    #expect(episodes.allSatisfy { $0.titre?.contains("S0") != true })
}

@Test func leGuideAccepteLesEcrituresLesPlusTordues() throws {
    let xml = """
    \u{feff}<?xml version="1.0"?><tv>
    <channel id="TF1.fr"><display-name lang="fr">TF1</display-name></channel>
    <channel id='c24'><display-name>France 24</display-name></channel>
    <programme start="20261228200000 +0100" stop="20261228210500 +0100" channel="TF1.fr"><title lang="fr">Le Bazar &amp; compagnie</title>
    <desc lang="fr"><![CDATA[Un résumé <avec> des signes & des accents.]]></desc></programme>
    <programme channel="TF1.fr" stop="20261228220000 +0100" start="20261228210500 +0100"><title>L&apos;&#233;t&#xE9;</title></programme>
    <programme start="20261228201500" stop="20261228203000" channel="c24"><title>Sans fuseau</title></programme>
    <programme start="20261220194500 +0000" stop="20261220201500 +0000" channel="c24"><title>Trop vieux</title></programme>
    </tv>
    """
    let chaines = [Chaine(id: "tf1", nom: "TF1", numero: 1, epg: "tf1.FR", cle: "tf1"), Chaine(id: "f24", nom: "France 24", numero: 2, cle: "france 24")]
    let jour = Date(timeIntervalSince1970: 1_798_416_000) // 28 décembre 2026, 0 h UTC
    let g = try lireXMLTV(Data(xml.utf8), chaines: chaines, fenetre: jour...jour.addingTimeInterval(2 * 86_400))
    #expect(g["tf1"]?.map(\.titre) == ["Le Bazar & compagnie", "L’été"])
    #expect(g["tf1"]?.first?.resume == "Un résumé <avec> des signes & des accents.")
    #expect(g["tf1"]?.first?.debut == jour.addingTimeInterval(19 * 3600))
    #expect(g["f24"]?.map(\.titre) == ["Sans fuseau"])
    #expect(g["f24"]?.first?.debut == jour.addingTimeInterval(20.25 * 3600))
}

@Test func laRechercheTrouveMalgreLesAccentsEtLesEspaces() async throws {
    let c = try await chargerSource(Source(id: "maison", nom: "Maison", acces: acces()))
    #expect(c.chercher("dernier meridien").films.first?.titre == "Le Dernier Méridien")
    #expect(c.chercher("LEDERNIERMERIDIEN").films.first?.titre == "Le Dernier Méridien")
    #expect(c.chercher("zzzz").vide)
    let sage = c.filtre(rayons: ["FR|"], adultes: false)
    #expect(sage.films.count < c.films.count && !sage.films.contains(where: \.adulte))
}

/// « 4K » n’est plus dans les titres, mais l’appli l’affiche à côté d’eux : on le tape donc dans la recherche.
@Test func laRechercheComprendLaQualite() throws {
    var b = Brut()
    b.categories = [(genre: .direct, cle: "1", nom: "EU | UK SPORTS"), (genre: .direct, cle: "2", nom: "EU | FRANCE CINEMA"), (genre: .films, cle: "3", nom: "[FR] FILMS 4K"), (genre: .films, cle: "4", nom: "[FR] ACTION")]
    let chaines = [("UK| ARENA UHD", "1"), ("FR| HEXA HD", "2"), ("FR| HEXA UHD", "2"), ("FR| HEXA CLUB HD", "2"), ("FR| FUGUE HD", "2"), ("FR| COMETE SD", "2")]
    for (i, x) in chaines.enumerated() { b.chaines.append(ChaineBrute(nom: x.0, categories: [x.1], acces: AccesFlux(flux: "c\(i)"))) }
    let films = [("La Veilleuse", "3"), ("Parasols", "4"), ("Le Grand Plongeon", "3"), ("Parasols et Pluie 4K", "4")]
    for (i, x) in films.enumerated() { b.films.append(OeuvreBrute(nom: x.0, ajout: Double(i), categories: [x.1], acces: AccesFlux(flux: "f\(i)"))) }
    let c = Etalage(try construireCatalogue(b, source: "s")).catalogue
    let chez = Set(c.categories.filter { $0.id.contains("france") || $0.genre == .films }.map(\.id))
    func trouvees(_ s: String) -> [String] { c.chercher(s, chez: chez).chaines.map { $0.nom.lowercased() } }
    #expect(c.chaines.count == 5, "les deux copies de HEXA n’en font qu’une")
    // Une qualité seule : le pays de l’utilisateur d’abord.
    #expect(trouvees("4K") == ["hexa", "arena"])
    #expect(trouvees("hd").count == 4)
    // Avec un nom : celles qui l’ont d’abord, puis celles qui ne l’ont pas.
    for s in ["hexa 4k", "HEXA UHD", "hexa ultra hd", "2160p hexa"] { #expect(trouvees(s) == ["hexa", "hexa club"], "\(s)") }
    #expect(trouvees("fugue 4k") == ["fugue"])
    #expect(trouvees("zzzz 4k").isEmpty)
    // La qualité vient aussi du nom de la catégorie ; les derniers ajouts d’abord.
    #expect(c.chercher("4k", chez: chez).films.map(\.titre) == ["Parasols et Pluie", "Le Grand Plongeon", "La Veilleuse"])
    #expect(c.chercher("parasols 4k", chez: chez).films.map(\.titre) == ["Parasols et Pluie", "Parasols"])
}

/// Dans la liste des versions, seul ce qui les distingue se lit.
@Test func uneVersionSeNommeParCeQuiLaDistingue() {
    func version(_ q: Qualite, _ l: Langue?, _ ext: String? = nil, _ source: String = "a") -> Version {
        var e = Etiquettes()
        (e.qualite, e.langue) = (q, l)
        return Version(source, AccesFlux(flux: "1", ext: ext), e)
    }
    func nommer(_ l: Version...) -> [String] {
        l.map { v in
            let n = l.nommer(v) { ["a": "Maison", "b": "Vacances"][$0] }
            return n.detail.isEmpty ? n.nom : "\(n.nom) / \(n.detail)"
        }
    }
    #expect(nommer(version(.uhd, .vf), version(.hd, .vf)) == ["4K", "HD"])
    #expect(nommer(version(.uhd, .vf, "mkv"), version(.uhd, .vost, "mkv")) == ["Français / 4K", "VO sous-titrée / 4K"])
    #expect(nommer(version(.uhd, .vf, "mkv"), version(.uhd, .vf, "mp4")) == ["4K / MKV", "4K / MP4"])
    #expect(nommer(version(.fhd, .vf), version(.fhd, .vf, nil, "b")) == ["Full HD / Maison", "Full HD / Vacances"])
    #expect(nommer(version(.hd, .vf), version(.uhd, nil)) == ["Français / HD", "4K"])
}
