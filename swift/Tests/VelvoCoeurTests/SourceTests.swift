import Foundation
import Testing
@testable import VelvoCoeur

private struct AccesRef: Decodable {
    var genre: String, serveur: String?, utilisateur: String?, motDePasse: String?, lien: String?, guide: String?
    var acces: Acces {
        genre == "xtream" ? .xtream(serveur: serveur ?? "", utilisateur: utilisateur ?? "", motDePasse: motDePasse ?? "") : .m3u(lien: lien ?? "", guide: guide)
    }
}
private struct Cas: Decodable { var brut: String, serveur: String?, lien: AccesRef?, message: AccesRef? }

@Test func messagesEtAdressesCommeLaReference() throws {
    let cas = try reference("sources", [Cas].self)
    #expect(cas.filter { $0.message != nil }.count >= 8)
    var ecarts: [String] = []
    for c in cas {
        if nettoyerServeur(c.brut) != c.serveur { ecarts.append("serveur « \(c.brut) » : \(nettoyerServeur(c.brut) ?? "rien"), voulu \(c.serveur ?? "rien")") }
        if xtreamDepuisLien(c.brut) != c.lien?.acces { ecarts.append("lien « \(c.brut) »") }
        if lireMessage(c.brut) != c.message?.acces { ecarts.append("message « \(c.brut) » : \(String(describing: lireMessage(c.brut)))") }
    }
    comparer(ecarts, sur: cas.count, "sources")
}
