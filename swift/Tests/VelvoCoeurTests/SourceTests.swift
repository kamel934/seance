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

/// Un serveur qui n’ouvre qu’à VLC ; « ferme.tv » n’ouvre à personne.
private final class Videur: URLProtocol {
    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func startLoading() {
        guard let u = request.url else { return }
        let ouvre = u.host() != "ferme.tv" && request.value(forHTTPHeaderField: "User-Agent")?.hasPrefix("VLC/") == true
        if let r = HTTPURLResponse(url: u, statusCode: ouvre ? 200 : 403, httpVersion: nil, headerFields: nil) { client?.urlProtocol(self, didReceive: r, cacheStoragePolicy: .notAllowed) }
        client?.urlProtocol(self, didLoad: Data((ouvre ? "entre" : "non").utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Test func unServeurQuiNOuvreQuAVlcOuvreAussiAVelvo() async throws {
    let c = URLSessionConfiguration.ephemeral
    c.protocolClasses = [Videur.self]
    let r = Reseau(session: URLSession(configuration: c))
    for _ in 1...2 {
        let d = try await r.donnees("http://mefiant.tv/player_api.php")
        #expect(d == Data("entre".utf8))
    }
    await #expect(throws: ErreurSource.refuse) { try await r.donnees("http://ferme.tv/player_api.php") }
}
