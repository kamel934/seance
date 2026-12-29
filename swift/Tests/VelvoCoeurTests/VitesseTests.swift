import Foundation
import Testing
@testable import VelvoCoeur

private struct Nom: Decodable { var brut: String }

private let morceaux = ["and", " and ", " AND ", "&", "+", "é", "É", "’", "–", "œ", "Œ", "½", "²", " ", "  ", "-", "(", ")", "Le ", "l'", "ß", "İ", "Ø", "ł", "Ž", "ж", "Й", "م", "🎬", "e\u{301}", "|", "\n", "\u{A0}", "a", "B", "9", "ǅ", "ÿ", "…", "™", "한", "ς", "Σ"]

@Test func laMiseAPlatRapideVautLaComplete() throws {
    var h = Hasard()
    var noms = try reference("titres", [Nom].self).map(\.brut)
    for u in UInt32(0x20)..<0x300 { if let c = Unicode.Scalar(u) { noms += ["a\(c)b", "\(c) x", "x\(c)"] } }
    for _ in 0..<8000 { noms.append((0..<Int.random(in: 1...9, using: &h)).map { _ in morceaux.randomElement(using: &h)! }.joined()) }
    let ecarts = noms.filter { plat($0) != platEntier($0) }
    comparer(ecarts.map { "« \($0) »\n   obtenu « \(plat($0)) »\n   voulu  « \(platEntier($0)) »" }, sur: noms.count, "mises à plat")
}

/// La même recherche, écrite simplement : la rapide doit toujours répondre pareil.
private func rangSimple(_ saisie: String, _ cle: String) -> Int? {
    let tout = plat(saisie), mots = tout.split(separator: " ").map { " \($0)" }, colle = tout.replacingOccurrences(of: " ", with: "")
    if cle.hasPrefix(tout) { return 0 }
    let espace = " " + cle
    if mots.allSatisfy({ espace.contains($0) }) {
        let article = ["le ", "la ", "les ", "l ", "un ", "une ", "des ", "the ", "a ", "an "].first { cle.hasPrefix($0) }
        return article.map { cle.dropFirst($0.count).hasPrefix(tout) } == true ? 1 : 2
    }
    guard colle.count > 3 else { return nil }
    let serre = cle.replacingOccurrences(of: " ", with: "")
    if serre.hasPrefix(colle) { return 3 }
    return cle.contains(tout) || (mots.count > 1 && serre.contains(colle)) ? 4 : nil
}

@Test func laRechercheRapideTrouvePareil() throws {
    var h = Hasard()
    // Sans les lettres composées de plusieurs signes : la rapide les trouve aussi quand il en manque un.
    let cles = Set(try reference("titres", [Nom].self).map { lireTitre($0.brut).cle }.filter { !$0.isEmpty && $0.count == $0.unicodeScalars.count }).sorted()
    var ecarts: [String] = [], n = 0, trouves: [Int: Int] = [:]
    func verifier(_ saisie: String, _ parmi: [String]) {
        guard let q = Requete(saisie) else { return }
        for c in parmi {
            n += 1
            let r = q.rang(c), voulu = rangSimple(saisie, c)
            trouves[r ?? -1, default: 0] += 1
            if r != voulu { ecarts.append("« \(saisie) » dans « \(c) » : \(r ?? -1) au lieu de \(voulu ?? -1)") }
        }
    }
    for s in ["a", "le", "l", "les", "the a", "un un", "z z"] { verifier(s, cles) }
    for _ in 0..<150 {
        let source = cles.randomElement(using: &h)!, l = Array(source)
        let de = Int.random(in: 0..<l.count, using: &h), a = min(l.count, de + Int.random(in: 1...9, using: &h))
        let debut = String(l[..<a]), mots = source.split(separator: " "), autres = [source] + cles.shuffled(using: &h).prefix(40)
        verifier(String(l[de..<a]), autres)
        verifier(debut, autres)
        verifier(debut.replacingOccurrences(of: " ", with: ""), autres)
        verifier(mots.reversed().joined(separator: " "), autres)
        verifier(mots.dropFirst().joined(separator: " "), autres)
        verifier(mots.dropFirst().joined(), autres)
    }
    comparer(ecarts, sur: n, "recherches")
    #expect(Set(trouves.keys) == [-1, 0, 1, 2, 3, 4], "tous les cas doivent se présenter : \(trouves)")
}

/// Les temps d’un gros catalogue, compilé comme sur l’iPhone :
/// VELVO_MESURE=1 swift test -c release -Xswiftc -enable-testing --filter vitesseDUnGrosCatalogue
@Test(.enabled(if: ProcessInfo.processInfo.environment["VELVO_MESURE"] != nil)) func vitesseDUnGrosCatalogue() throws {
    let h = ContinuousClock()
    func mesurer(_ quoi: String, sous limite: Duration, _ faire: () throws -> Void) rethrows {
        let t = try h.measure(faire)
        print("MESURE \(quoi) : \(String(format: "%.1f", Double(t.components.seconds) * 1000 + Double(t.components.attoseconds) / 1e15)) ms")
        #expect(t < limite, "\(quoi) prend trop de temps")
    }
    let genres = ["Le Dernier Méridien", "Canal du Nord", "L’Été des Marées", "THE LONG NIGHT", "Cœur de velours", "Nuit & Brouillard d'été", "Une histoire sans fin"]
    var b = Brut()
    for i in 0..<400 { b.categories.append((genre: .films, cle: "\(i)", nom: "EU | PAYS\(i / 10) THEME \(i % 10)")) }
    for i in 0..<60_000 { b.films.append(.init(nom: "|FR| \(genres[i % 7]) \(i) (\(1980 + i % 45)) 4K VOSTFR", affiche: "http://x/\(i).jpg", ajout: Double(i * 7 % 60_000), categories: ["\(i % 400)"], acces: AccesFlux(flux: "\(i)", ext: "mkv"))) }
    let brut = b
    var c = Catalogue()
    try mesurer("rangement de 60 000 films", sous: .seconds(20)) { c = try construireCatalogue(brut, source: "s") }
    #expect(c.films.count > 59_000)
    let noms = brut.films.map(\.nom)
    mesurer("60 000 mises à plat, règle complète", sous: .seconds(20)) { for n in noms { _ = platEntier(n) } }
    mesurer("60 000 mises à plat", sous: .seconds(1)) { for n in noms { _ = plat(n) } }
    mesurer("recherche simple de « canal du »", sous: .seconds(20)) { _ = c.films.filter { rangSimple("canal du", $0.cle) != nil } }
    let chez = Set(c.categories.prefix(10).map(\.id))
    for s in ["l", "ca", "canal du", "dernier meridien 599", "coeurdevelours", "4k", "canal 4k", "zzzz"] {
        var n = 0
        mesurer("recherche de « \(s) »", sous: .milliseconds(150)) { n = c.chercher(s, limite: 200, chez: chez).films.count }
        #expect((n == 0) == (s == "zzzz"))
    }
    let t = Date(timeIntervalSince1970: 1_798_416_000)
    let chaines = (0..<500).map { Chaine(id: "c\($0)", nom: "Chaîne \($0)", numero: $0, cle: "chaine \($0)") }
    let journee = (0..<90).map { i in
        let debut = t.addingTimeInterval(Double(i) * 1800)
        return Programme(debut: debut, fin: debut.addingTimeInterval(1800), titre: "\(genres[i % 7]), épisode \(i)")
    }
    var guide: GuideTV = [:]
    for x in chaines { guide[x.id] = journee }
    mesurer("recherche dans 45 000 programmes", sous: .milliseconds(300)) { #expect(chercherProgrammes(guide, chaines, "marees", maintenant: t, limite: 20).count == 20) }
    // Un guide de 100 000 programmes, dont un sur dix pour nos chaînes.
    var xml = "<tv>"
    for i in 0..<100_000 {
        let heure = String(format: "%02d", i % 24)
        xml += "<programme start=\"20261228\(heure)0000 +0100\" stop=\"20261228\(heure)5900 +0100\" channel=\"\(i % 10 == 0 ? "c" : "x")\(i % 500).fr\"><title lang=\"fr\">\(genres[i % 7])</title><desc lang=\"fr\"><![CDATA[Le résumé du programme \(i), qui raconte en deux phrases ce que l’on va voir ce soir.]]></desc></programme>\n"
    }
    let guidees = (0..<500).map { Chaine(id: "c\($0)", nom: "Chaîne \($0)", numero: $0, epg: "C\($0).fr", cle: "chaine \($0)") }
    let donnees = Data(xml.utf8), fenetre = t.addingTimeInterval(-86_400)...t.addingTimeInterval(2 * 86_400)
    var lu: GuideTV = [:]
    try mesurer("guide de 100 000 programmes, \(donnees.count >> 20) Mo", sous: .seconds(3)) { lu = try lireXMLTV(donnees, chaines: guidees, fenetre: fenetre) }
    #expect(lu.count == 50)
    mesurer("étalage", sous: .seconds(5)) { _ = Etalage(c) }
    mesurer("liste des préfixes", sous: .milliseconds(500)) { #expect(c.prefixes(.films, region: "FR", langue: "fr").count == 1) }
    let masquees = Set(c.categories.dropFirst(100).map(\.id))
    mesurer("tri de ce que l’on garde", sous: .milliseconds(500)) { #expect(c.filtre(masquees: masquees, adultes: false).films.count < c.films.count) }
}
