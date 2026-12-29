import Foundation
import Testing
@testable import VelvoCoeur

// La lecture du guide avant qu’elle ne passe octet par octet : plus lente, plus simple, elle dit ce que la rapide doit rendre.

private let entite = Motif(#"&(?:#x([0-9a-f]+)|#(\d+)|(\w+));"#, sansCasse: true)
private let balise = Motif(#"<[^>]*>"#)
private let brute = Motif(#"<!\[CDATA\[([\s\S]*?)\]\]>"#)
private let nommees = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "’", "nbsp": " ", "eacute": "é"]
private let formeInstant = Motif(#"^(\d{4})(\d\d)(\d\d)(\d\d)?(\d\d)?(\d\d)?\s*(?:([+-])(\d\d):?(\d\d))?"#)
private let nomAffiche = Motif(#"<display-name[^>]*>([^<]*)</display-name>"#, sansCasse: true)
private let element = Motif(#"<(programme|channel)[^>]*>[\s\S]*?</\1>"#)

private func decoder(_ s: String) -> String {
    func simple(_ s: String) -> String {
        entite.remplacer(balise.remplacer(s, par: " ")) { t in
            if let nom = t[3] { return nommees[nom.lowercased()] ?? t.tout }
            let code = t[1].flatMap { UInt32($0, radix: 16) } ?? t[2].flatMap { UInt32($0) } ?? 0
            return Unicode.Scalar(code).map { String(Character($0)) } ?? ""
        }
    }
    var sortie = "", reste = s
    while let t = brute.premier(reste) {
        sortie += simple(t.avant) + (t[1] ?? "")
        reste = t.apres
    }
    return (sortie + simple(reste)).components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
}

private func instant(_ s: String?) -> Date? {
    guard let m = formeInstant.premier(s?.rogne ?? "") else { return nil }
    func n(_ i: Int) -> Int { m[i].flatMap { Int($0) } ?? 0 }
    var c = Calendar(identifier: .gregorian)
    c.timeZone = .gmt
    let d = c.date(from: DateComponents(year: n(1), month: n(2), day: n(3), hour: n(4), minute: n(5), second: n(6)))
    return d?.addingTimeInterval(Double((n(8) * 60 + n(9)) * (m[7] == "-" ? 60 : -60)))
}

private func attribut(_ tete: String, _ nom: String) -> String? { Motif("\\s\(nom)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')", sansCasse: true).premier(tete).flatMap { $0[1] ?? $0[2] } }
private func enfant(_ bloc: String, _ nom: String) -> String? {
    let lu = Motif("<\(nom)(?:\\s[^>]*)?>([\\s\\S]*?)</\(nom)>", sansCasse: true).premier(bloc)?[1].map(decoder)
    return lu?.isEmpty == true ? nil : lu
}

func guideSimple(_ xml: String, chaines: [Chaine], fenetre: ClosedRange<Date>) -> GuideTV {
    func compact(_ s: String) -> String { plat(s).replacingOccurrences(of: " ", with: "") }
    var liens: [String: [String]] = [:], guide: GuideTV = [:]
    for c in chaines { if let e = c.epg { liens[decoder(e).lowercased(), default: []].append(c.id) } }
    for m in element.tous(xml) {
        let bloc = m.tout, tete = String(bloc.prefix { $0 != ">" })
        if m[1] == "channel" {
            let id = decoder(attribut(tete, "id") ?? "").lowercased()
            if id.isEmpty || chaines.contains(where: { decoder($0.epg ?? "").lowercased() == id }) { continue }
            let noms: [[String]] = nomAffiche.tous(bloc).map { n in chaines.filter { $0.epg == nil && compact($0.nom) == compact(decoder(n[1] ?? "")) }.map(\.id) }
            if let l = noms.first(where: { !$0.isEmpty }) { liens[id] = l }
        } else if let de = instant(attribut(tete, "start")), let a = instant(attribut(tete, "stop")), a > de, a >= fenetre.lowerBound, de <= fenetre.upperBound {
            let dedans = String(bloc.dropFirst(tete.count + 1))
            guard let titre = enfant(dedans, "title") else { continue }
            for id in attribut(tete, "channel").flatMap({ liens[decoder($0).lowercased()] }) ?? [] { guide[id, default: []].append(Programme(debut: de, fin: a, titre: titre, resume: enfant(dedans, "desc"))) }
        }
    }
    return guide.mapValues { l in
        var vus: Set<Date> = []
        return trierStable(l) { $0.debut < $1.debut }.filter { vus.insert($0.debut).inserted }
    }
}

private let jour = Date(timeIntervalSince1970: 1_798_416_000) // 28 décembre 2026, 0 h UTC

@Test func leGuideRapideLitPareil() throws {
    var h = Hasard()
    let chaines = [
        Chaine(id: "tf1", nom: "TF1", numero: 1, epg: "tf1.FR", cle: "tf1"), Chaine(id: "ae", nom: "A&E", numero: 2, epg: "A&E.us", cle: "a et e"),
        Chaine(id: "f24", nom: "France 24", numero: 3, cle: "france 24"), Chaine(id: "ete", nom: "Été TV", numero: 4, cle: "ete tv"), Chaine(id: "tf1b", nom: "TF1 bis", numero: 5, epg: "TF1.fr", cle: "tf1 bis"),
    ]
    func un(_ l: [String]) -> String { l.randomElement(using: &h)! }
    func texte() -> String {
        let bouts = ["Le Bazar", " &amp; ", "&#233;t&#xE9;", "l&apos;", "<b>gras</b>", "<![CDATA[Un <vrai> résumé & des signes]]>", "  ", "\n\t", "\u{A0}", "’", "é", "مساء", "&inconnu;", "&", "a", "9", "🎬"]
        return (0..<Int.random(in: 0...5, using: &h)).map { _ in un(bouts) }.joined()
    }
    func date() -> String {
        let heure = String(format: "%02d", Int.random(in: 0...23, using: &h)), minute = un(["00", "15", "59"])
        let base = un(["20261227", "20261228", "20261228", "20261229", "20270101", "20240229"])
        return un(["", "", " "]) + un(["\(base)\(heure)\(minute)00", "\(base)\(heure)\(minute)00", "\(base)\(heure)\(minute)", base, "\(base)\(heure)", "abc", "", "2026122"]) + un([" +0100", "+0100", " -0530", " +05:30", "", " UTC", " +1", "Z"])
    }
    func attributs(_ l: [(String, String)]) -> String {
        l.shuffled(using: &h).map { nom, v in
            let g = un(["\"", "\"", "'"])
            return un([" ", " ", "\n  ", "\t"]) + un([nom, nom, nom.uppercased()]) + un(["=", "=", " = "]) + g + v + g
        }.joined()
    }
    func enfants() -> String {
        let titre = un(["<title lang=\"fr\">\(texte())</title>", "<title>\(texte())</title>", "<TITLE>\(texte())</TITLE>", "<title/>", "<title>sans fin", "<titles>autre</titles><title >\(texte())</title>"])
        let l = [titre, un(["", "<desc>\(texte())</desc>", "<desc lang='fr'>\(texte())</desc>"]), un(["", "<category>Film</category>", "<icon src=\"http://x/y.png\"/>", "<title>second</title>"])]
        return (Bool.random(using: &h) ? l : l.reversed()).joined(separator: un(["", "\n    "]))
    }
    var ecarts: [String] = [], n = 0
    for _ in 0..<250 {
        var xml = un(["<?xml version=\"1.0\"?><tv>", "<tv generator-info-name='x'>", ""])
        for id in ["TF1.fr", "c24", "a&amp;e.us", "ete"] {
            let nom = un(["TF1", "France 24", "FRANCE  24", "Été TV", "ete tv", "A&amp;E", "Autre"])
            let autre = un(["Rien", "Été tv"])
            xml += "<channel\(attributs([("id", id)]))><display-name lang=\"fr\">\(autre)</display-name><display-name>\(nom)</display-name></channel>\n"
        }
        for _ in 0..<12 {
            let l = [("start", date()), ("stop", date()), ("channel", un(["TF1.fr", "tf1.FR", "c24", "A&amp;E.us", "a&e.us", "ete", "ailleurs"])), ("pdc-start", "20261228")]
            let tete = attributs(Bool.random(using: &h) ? l : Array(l.dropLast()))
            xml += un(["", "\n", "<!-- note -->"])
            xml += "<programme\(tete)>\(enfants())</programme>"
        }
        xml += un(["</tv>", "", "<programme start="])
        let f = jour.addingTimeInterval(-7200)...jour.addingTimeInterval(86_400)
        let lu = try lireXMLTV(Data(xml.utf8), chaines: chaines, fenetre: f), voulu = guideSimple(xml, chaines: chaines, fenetre: f)
        n += voulu.values.map(\.count).reduce(0, +)
        if lu != voulu { ecarts.append("\(xml)\n   obtenu \(lu)\n   voulu  \(voulu)") }
    }
    comparer(ecarts, sur: n, "guides")
}

@Test func unGuideAbimeRendCeQuIlPeut() throws {
    let chaines = [Chaine(id: "a", nom: "A", numero: 1, epg: "a", cle: "a"), Chaine(id: "b", nom: "Bé", numero: 2, cle: "be")]
    func titres(_ d: Data) throws -> [String] { try lireXMLTV(d, chaines: chaines, fenetre: jour...jour.addingTimeInterval(86_400))["a"]?.map(\.titre) ?? [] }
    let un = "<programme start=\"20261228100000\" stop=\"20261228110000\" channel=\"a\"><title>Un</title></programme>"
    let deux = "<programme start=\"20261228200000\" stop=\"20261228210000\" channel=\"a\"><title>Deux</title></programme>"
    let vides = try titres(Data("<tv><channel id=\"x\"/>\(un)<channel id=\"y\" />\(deux)</tv>".utf8))
    #expect(vides == ["Un", "Deux"], "des chaînes sans contenu")
    let coupe = try titres(Data("<tv>\(un)<programme start=\"2026".utf8))
    #expect(coupe == ["Un"], "coupé en plein milieu")
    let latin = try #require("<tv>\(un.replacingOccurrences(of: "Un", with: "L'été"))</tv>".data(using: .isoLatin1))
    let ete = try titres(latin)
    #expect(ete == ["L'été"], "en Latin-1")
    let rien = try titres(Data()), presque = try titres(Data("<".utf8))
    #expect(rien.isEmpty && presque.isEmpty)
}
