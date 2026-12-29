import Foundation

public typealias GuideTV = [String: [Programme]]

private let entite = Motif(#"&(?:#x([0-9a-f]+)|#(\d+)|(\w+));"#, sansCasse: true)
private let balise = Motif(#"<[^>]*>"#)
private let brute = Motif(#"<!\[CDATA\[([\s\S]*?)\]\]>"#)
private let nommees = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "’", "nbsp": " ", "eacute": "é", "egrave": "è", "agrave": "à", "ccedil": "ç"]

private func decoder(_ s: String) -> String {
    // Le plus souvent, il n’y a rien à décoder.
    if !s.utf8.contains(0x26), !s.utf8.contains(0x3C) { return resserrer(s) }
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
    return resserrer(sortie + simple(n.substring(from: fin)))
}

/// Des blancs à la suite n’en font qu’un ; aucun au début ni à la fin.
private func resserrer(_ s: String) -> String {
    var sortie = String.UnicodeScalarView()
    var blanc = false
    for c in s.unicodeScalars {
        if c.value <= 32 || (c.value > 126 && c.properties.isWhitespace) { blanc = true } else {
            if blanc, !sortie.isEmpty { sortie.append(" ") }
            blanc = false
            sortie.append(c)
        }
    }
    return String(sortie)
}

/// Un guide pèse souvent cent mégaoctets, pour des centaines de milliers de programmes : il se lit octet par octet.
private struct Octets {
    let t: UnsafeRawBufferPointer

    static func estBlanc(_ o: UInt8) -> Bool { o == 32 || (9...13).contains(o) }

    func chercher(_ o: UInt8, _ de: Int, _ a: Int) -> Int? {
        guard let p = t.baseAddress, de < a, let la = memchr(p + de, Int32(o), a - de) else { return nil }
        return UnsafeRawPointer(la) - p
    }
    func chercher(_ mot: [UInt8], _ de: Int, _ a: Int) -> Int? {
        guard let p = t.baseAddress, de < a, let la = memmem(p + de, a - de, mot, mot.count) else { return nil }
        return UnsafeRawPointer(la) - p
    }
    func exact(_ mot: [UInt8], _ i: Int, _ fin: Int) -> Bool {
        guard let p = t.baseAddress, i + mot.count <= fin else { return false }
        return memcmp(p + i, mot, mot.count) == 0
    }
    /// Ce mot, donné en minuscules, est-il écrit ici, quelle que soit la casse ?
    func la(_ mot: [UInt8], _ i: Int, _ fin: Int) -> Bool {
        guard i + mot.count <= fin else { return false }
        for j in mot.indices where t[i + j] | 32 != mot[j] { return false }
        return true
    }
    func texte(_ r: Range<Int>) -> String {
        let o = UnsafeRawBufferPointer(rebasing: t[r])
        return String(validating: o, as: UTF8.self) ?? enTexte(Data(o))
    }

    /// La valeur d’un attribut, entre guillemets ou apostrophes.
    func attribut(_ nom: [UInt8], _ de: Int, _ fin: Int) -> Range<Int>? {
        for i in de..<fin where Self.estBlanc(t[i]) && la(nom, i + 1, fin) {
            var j = apresBlancs(i + 1 + nom.count, fin)
            guard j < fin, t[j] == 0x3D else { continue }
            j = apresBlancs(j + 1, fin)
            if j < fin, t[j] == 0x22 || t[j] == 0x27, let bout = chercher(t[j], j + 1, fin) { return (j + 1)..<bout }
        }
        return nil
    }
    private func apresBlancs(_ de: Int, _ fin: Int) -> Int {
        var i = de
        while i < fin, Self.estBlanc(t[i]) { i += 1 }
        return i
    }

    /// Le contenu du prochain élément de ce nom ; `de` passe derrière lui.
    func enfant(_ nom: [UInt8], _ de: inout Int, _ fin: Int) -> Range<Int>? {
        while let p = chercher(0x3C, de, fin) {
            de = p + 1
            let i = de + nom.count
            guard la(nom, de, fin), i < fin, t[i] == 0x3E || Self.estBlanc(t[i]), let ouvert = chercher(0x3E, i, fin) else { continue }
            var j = ouvert + 1
            while let q = chercher(0x3C, j, fin) {
                j = q + 1
                let bout = q + 2 + nom.count
                guard bout < fin, t[j] == 0x2F, t[bout] == 0x3E, la(nom, q + 2, fin) else { continue }
                de = bout + 1
                return (ouvert + 1)..<q
            }
            return nil
        }
        return nil
    }

    /// « 20261228204500 +0100 » ; sans fuseau, c’est l’heure universelle.
    func instant(_ r: Range<Int>?) -> Date? {
        guard let r else { return nil }
        var i = apresBlancs(r.lowerBound, r.upperBound)
        func nombre(_ n: Int) -> Int? {
            guard i + n <= r.upperBound else { return nil }
            var v = 0
            for o in t[i..<(i + n)] {
                guard (0x30...0x39).contains(o) else { return nil }
                v = v * 10 + Int(o) - 0x30
            }
            i += n
            return v
        }
        guard let annee = nombre(4), let mois = nombre(2), let jour = nombre(2) else { return nil }
        let heure = nombre(2) ?? 0, minute = nombre(2) ?? 0, seconde = nombre(2) ?? 0
        var decalage = 0
        i = apresBlancs(i, r.upperBound)
        if i < r.upperBound, t[i] == 0x2B || t[i] == 0x2D {
            let sens = t[i] == 0x2D ? -60 : 60
            i += 1
            if let h = nombre(2) {
                if i < r.upperBound, t[i] == 0x3A { i += 1 }
                if let m = nombre(2) { decalage = sens * (h * 60 + m) }
            }
        }
        // Jours depuis 1970, calendrier grégorien : bien plus rapide que `Calendar`.
        let a = mois <= 2 ? annee - 1 : annee
        let ere = a / 400, an = a - ere * 400
        let jourAn = (153 * (mois + (mois > 2 ? -3 : 9)) + 2) / 5 + jour - 1
        let jours = ere * 146_097 + an * 365 + an / 4 - an / 100 + jourAn - 719_468
        return Date(timeIntervalSince1970: Double(jours * 86_400 + heure * 3600 + minute * 60 + seconde - decalage))
    }
}

/// Deux écritures du même identifiant de chaîne se valent : « A&E.us » et « A&amp;E.us ».
private func memeId(_ s: String) -> String { decoder(s).lowercased() }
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

    func mot(_ s: String) -> [UInt8] { Array(s.utf8) }
    let programme = mot("programme"), canal = mot("channel"), finProgramme = mot("</programme>"), finCanal = mot("</channel>")
    let motId = mot("id"), motDebut = mot("start"), motFin = mot("stop"), motTitre = mot("title"), motResume = mot("desc"), motNom = mot("display-name")
    try d.withUnsafeBytes { (tout: UnsafeRawBufferPointer) in
        let o = Octets(t: tout)
        var i = 0
        var n = 0
        while let debut = o.chercher(0x3C, i, tout.count) {
            let estProgramme = o.exact(programme, debut + 1, tout.count)
            guard estProgramme || o.exact(canal, debut + 1, tout.count) else { i = debut + 1; continue }
            n += 1
            if n % 2000 == 0 { try Task.checkCancellation() }
            guard let finTete = o.chercher(0x3E, debut, tout.count) else { break }
            i = finTete + 1
            // Un élément vide : « <channel id="x"/> ».
            if tout[finTete - 1] == 0x2F { continue }
            guard let fin = o.chercher(estProgramme ? finProgramme : finCanal, i, tout.count) else { break }
            var (de, dans) = (i, i)
            i = fin + (estProgramme ? finProgramme : finCanal).count
            if !estProgramme {
                guard let r = o.attribut(motId, debut, finTete) else { continue }
                let id = memeId(o.texte(r))
                if id.isEmpty || parEpg[id] != nil { continue }
                while let nom = o.enfant(motNom, &de, fin) {
                    guard let l = parNom[compact(decoder(o.texte(nom)))] else { continue }
                    liens[id] = l
                    break
                }
                continue
            }
            guard let r = o.attribut(canal, debut, finTete) else { continue }
            let ecrit = o.texte(r), ids: [String]
            if let l = connues[ecrit] { ids = l } else {
                let id = memeId(ecrit)
                ids = parEpg[id] ?? liens[id] ?? []
                connues[ecrit] = ids
            }
            guard !ids.isEmpty, let depart = o.instant(o.attribut(motDebut, debut, finTete)), let arret = o.instant(o.attribut(motFin, debut, finTete)) else { continue }
            guard arret > depart, arret >= fenetre.lowerBound, depart <= fenetre.upperBound, let t = o.enfant(motTitre, &de, fin) else { continue }
            let titre = decoder(o.texte(t)), resume = o.enfant(motResume, &dans, fin).map { decoder(o.texte($0)) }
            if titre.isEmpty { continue }
            let p = Programme(debut: depart, fin: arret, titre: titre, resume: resume?.isEmpty == true ? nil : resume)
            for id in ids { guide[id, default: []].append(p) }
        }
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
            let lu = try await aPart {
                let texte = try decompresser(recu)
                defer { if texte != recu { try? FileManager.default.removeItem(at: texte) } }
                return try lireXMLTV(Data(contentsOf: texte, options: .alwaysMapped), chaines: chaines, fenetre: fenetre)
            }
            guide.merge(lu) { ancien, _ in ancien }
        } catch let e as CancellationError { throw e } catch { continue }
    }
    return guide
}
