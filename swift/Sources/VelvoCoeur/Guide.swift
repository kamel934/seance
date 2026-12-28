import Foundation

public typealias GuideTV = [String: [Programme]]

private let entite = Motif(#"&(?:#x([0-9a-f]+)|#(\d+)|(\w+));"#, sansCasse: true)
private let balise = Motif(#"<[^>]*>"#)
private let brute = Motif(#"<!\[CDATA\[([\s\S]*?)\]\]>"#)
private let blancs = Motif(#"\s+"#)
private let nommees = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "’", "nbsp": " ", "eacute": "é", "egrave": "è", "agrave": "à", "ccedil": "ç"]

private func decoder(_ s: String) -> String {
    func simple(_ s: String) -> String {
        guard s.contains("&") || s.contains("<") else { return s }
        return entite.remplacer(balise.remplacer(s, par: " ")) { t in
            if let nom = t[3] { return nommees[nom.lowercased()] ?? t.tout }
            let code = t[1].flatMap { UInt32($0, radix: 16) } ?? t[2].flatMap { UInt32($0) } ?? 0
            return code > 0 ? Unicode.Scalar(code).map { String(Character($0)) } ?? "" : ""
        }
    }
    var sortie = ""
    var fin = 0
    let n = s as NSString
    for t in s.contains("<![CDATA[") ? brute.tous(s) : [] {
        sortie += simple(n.substring(with: NSRange(location: fin, length: t.resultat.range.location - fin))) + (t[1] ?? "")
        fin = NSMaxRange(t.resultat.range)
    }
    return blancs.remplacer(sortie + simple(n.substring(from: fin)), par: " ").rogne
}

private let formeInstant = Motif(#"^(\d{4})(\d\d)(\d\d)(\d\d)?(\d\d)?(\d\d)?\s*(?:([+-])(\d\d):?(\d\d))?"#)

/// « 20261228204500 +0100 » ; sans fuseau, c’est l’heure universelle.
private func instant(_ s: String?) -> Date? {
    guard let m = formeInstant.premier(s?.rogne ?? "") else { return nil }
    func n(_ i: Int) -> Int { m[i].flatMap { Int($0) } ?? 0 }
    // Jours depuis 1970, calendrier grégorien : bien plus rapide que `Calendar` pour un million de dates.
    let a = n(2) <= 2 ? n(1) - 1 : n(1)
    let ere = a / 400, an = a - ere * 400
    let jourAn = (153 * (n(2) + (n(2) > 2 ? -3 : 9)) + 2) / 5 + n(3) - 1
    let jours = ere * 146_097 + an * 365 + an / 4 - an / 100 + jourAn - 719_468
    let decalage = (n(8) * 60 + n(9)) * 60 * (m[7] == "-" ? -1 : 1)
    return Date(timeIntervalSince1970: Double(jours * 86_400 + n(4) * 3600 + n(5) * 60 + n(6) - decalage))
}

private let attributs = Dictionary(uniqueKeysWithValues: ["id", "channel", "start", "stop"].map { ($0, Motif("\\s\($0)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')", sansCasse: true)) })
private func attribut(_ balise: String, _ nom: String) -> String? { attributs[nom]?.premier(balise).flatMap { $0[1] ?? $0[2] } }
private let enfants = Dictionary(uniqueKeysWithValues: ["title", "desc"].map { ($0, Motif("<\($0)(?:\\s[^>]*)?>([\\s\\S]*?)</\($0)>", sansCasse: true)) })
private func enfant(_ bloc: String, _ nom: String) -> String? { enfants[nom]?.premier(bloc)?[1].map(decoder).flatMap { $0.isEmpty ? nil : $0 } }
private let nomAffiche = Motif(#"<display-name[^>]*>([^<]*)</display-name>"#, sansCasse: true)

/// Deux écritures du même identifiant de chaîne se valent : « A&E.us » et « A&amp;E.us ».
private func memeId(_ s: String?) -> String { decoder(s ?? "").lowercased() }
private func compact(_ s: String) -> String { plat(s).replacingOccurrences(of: " ", with: "") }

/// Lit un guide XMLTV, souvent mal formé et énorme : seuls les programmes de nos chaînes, dans la fenêtre, sont gardés.
func lireXMLTV(_ d: Data, chaines: [Chaine], fenetre: ClosedRange<Date>) throws -> GuideTV {
    var parEpg: [String: [String]] = [:]
    var parNom: [String: [String]] = [:]
    for c in chaines {
        if let e = c.epg { parEpg[memeId(e), default: []].append(c.id) } else { parNom[compact(c.nom), default: []].append(c.id) }
    }
    /// Identifiant tel qu’il est écrit → nos chaînes ; vide : une chaîne que l’on n’a pas.
    var connues: [String: [String]] = [:]
    var liens: [String: [String]] = [:]
    var guide: GuideTV = [:]

    let ouvre = Data("<".utf8), programme = Data("programme".utf8), canal = Data("channel".utf8)
    let finProgramme = Data("</programme>".utf8), finCanal = Data("</channel>".utf8), finBalise = Data(">".utf8)
    var i = d.startIndex
    var n = 0
    while let debut = d.range(of: ouvre, in: i..<d.endIndex)?.lowerBound {
        let nom = d.index(after: debut)
        let estProgramme = d[nom...].starts(with: programme)
        guard estProgramme || d[nom...].starts(with: canal) else { i = nom; continue }
        n += 1
        if n % 2000 == 0 { try Task.checkCancellation() }
        guard let fin = d.range(of: estProgramme ? finProgramme : finCanal, in: nom..<d.endIndex) else { break }
        i = fin.upperBound
        if !estProgramme {
            let bloc = enTexte(d[debut..<fin.upperBound])
            let id = memeId(attribut(bloc, "id"))
            if id.isEmpty || parEpg[id] != nil { continue }
            if let l = nomAffiche.tous(bloc).lazy.compactMap({ parNom[compact(decoder($0[1] ?? ""))] }).first { liens[id] = l }
            continue
        }
        guard let finTete = d.range(of: finBalise, in: nom..<fin.upperBound) else { continue }
        let tete = enTexte(d[debut..<finTete.upperBound])
        guard let ecrit = attribut(tete, "channel") else { continue }
        let ids: [String]
        if let l = connues[ecrit] { ids = l } else {
            let id = memeId(ecrit)
            ids = parEpg[id] ?? liens[id] ?? []
            connues[ecrit] = ids
        }
        guard !ids.isEmpty, let de = instant(attribut(tete, "start")), let a = instant(attribut(tete, "stop")), a > de, a >= fenetre.lowerBound, de <= fenetre.upperBound else { continue }
        let bloc = enTexte(d[finTete.upperBound..<fin.upperBound])
        guard let titre = enfant(bloc, "title") else { continue }
        let p = Programme(debut: de, fin: a, titre: titre, resume: enfant(bloc, "desc"))
        for id in ids { guide[id, default: []].append(p) }
    }
    return guide.mapValues { l in
        var dernier: Date?
        return trierStable(l) { $0.debut < $1.debut }.filter { p in
            defer { dernier = p.debut }
            return p.debut != dernier
        }
    }
}

/// Lit un ou plusieurs guides ; un guide en panne n’empêche pas de lire les autres.
public func chargerGuide(_ adresses: [String], chaines: [Chaine], fenetre: ClosedRange<Date>, reseau: Reseau = Reseau()) async throws -> GuideTV {
    var guide: GuideTV = [:]
    for adresse in adresses {
        do {
            let recu = try await reseau.fichier(adresse)
            defer { try? FileManager.default.removeItem(at: recu) }
            let texte = try decompresser(recu)
            defer { if texte != recu { try? FileManager.default.removeItem(at: texte) } }
            let lu = try lireXMLTV(Data(contentsOf: texte, options: .alwaysMapped), chaines: chaines, fenetre: fenetre)
            guide.merge(lu) { ancien, _ in ancien }
        } catch let e as CancellationError { throw e } catch { continue }
    }
    return guide
}
