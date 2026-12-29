import Foundation

// Lecture des noms tels que les fournisseurs les écrivent.
// « |FR| Titanic (1997) 4K » devient le film Titanic, 1997, en 4K, en français : les doublons se retrouvent
// ensuite par leur clé, et l’écran n’affiche que le vrai titre.

public enum Qualite: String, Codable, Sendable, CaseIterable { case uhd = "4K", fhd = "FHD", hd = "HD", sd = "SD", cam = "CAM" }
public enum Langue: String, Codable, Sendable, CaseIterable { case vf = "VF", vost = "VOST", vo = "VO", multi = "MULTI" }

public struct Etiquettes: Equatable, Sendable {
    public var qualite: Qualite?
    public var langue: Langue?
    public var pays: String?
    public var hdr = false
    /// Vidéo en H.265 : lue par l’iPhone, pas par tous les téléviseurs.
    public var hevc = false
    public init() {}
}

public struct TitreLu: Sendable {
    public var titre: String
    public var annee: Int?
    public var etiquettes: Etiquettes
    /// Identique pour toutes les écritures du même titre, sans l’année.
    public var cle: String
}

public struct ChaineLue: Sendable {
    public var nom: String
    public var etiquettes: Etiquettes
    public var cle: String
    /// Ligne de décoration (« ##### SPORT ##### »), pas une vraie chaîne.
    public var separateur: Bool
}

public struct CategorieLue: Sendable {
    public var nom: String
    public var etiquettes: Etiquettes
    public var cle: String
    public var adulte: Bool
}

// MARK: - Comparaison

private let ponctuation = Motif(#"[^a-z0-9\u0370-\u052f\u0590-\u06ff\u0750-\u077f\u0900-\u0e7f\u1100-\u11ff\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]+"#)

/// Texte sans accents, casse ni ponctuation, pour comparer et chercher.
public func plat(_ texte: String) -> String { platVite(texte) ?? platEntier(texte) }

/// Ce que devient chaque caractère latin accentué ou de ponctuation, d’après la règle complète ; vide pour un signe, `nil` quand elle seule sait faire.
private let latins: [[UInt8]?] = (0..<0x280).map { u in
    guard u >= 0x80, let c = Unicode.Scalar(UInt32(u)) else { return nil }
    let l = Array(platEntier(String(Character(c))).utf8)
    return l.contains(32) ? nil : l
}

/// La même règle, octet par octet, pour l’alphabet latin : un catalogue entier y passe plusieurs fois. `nil` pour les autres écritures.
private func platVite(_ texte: String) -> String? {
    var texte = texte
    return texte.withUTF8 { t -> String? in
        var s: [UInt8] = []
        s.reserveCapacity(t.count + 8)
        var i = 0
        while i < t.count {
            let o = t[i]
            i += 1
            var mot: [UInt8]?
            switch o {
            case 0x61...0x7A, 0x30...0x39:
                s.append(o)
                continue
            case 0x41...0x5A:
                s.append(o + 32)
                continue
            case 0x26: mot = [0x65, 0x74] // & : « et »
            case 0x2B: mot = [0x70, 0x6C, 0x75, 0x73] // + : « plus »
            case 0..<0x80: break
            case 0xC2...0xC9 where i < t.count:
                guard let l = latins[(Int(o) & 0x1F) << 6 | Int(t[i]) & 0x3F] else { return nil }
                i += 1
                if !l.isEmpty {
                    s += l
                    continue
                }
            // Tirets, apostrophes et guillemets typographiques.
            case 0xE2 where i + 1 < t.count && t[i] == 0x80: i += 2
            default: return nil
            }
            // Une suite de signes ne laisse qu’un espace.
            if s.last != 32 { s.append(32) }
            if let mot {
                s += mot
                s.append(32)
            }
        }
        // « and » vaut « et ».
        var r: [UInt8] = []
        r.reserveCapacity(s.count)
        i = 0
        while i < s.count {
            if s[i] == 32, i + 4 < s.count, s[i + 1] == 0x61, s[i + 2] == 0x6E, s[i + 3] == 0x64, s[i + 4] == 32 {
                r += [32, 0x65, 0x74, 32]
                i += 5
            } else {
                r.append(s[i])
                i += 1
            }
        }
        let debut = r.first == 32 ? 1 : 0, fin = r.count > 1 && r.last == 32 ? r.count - 1 : r.count
        return String(decoding: r[debut..<max(debut, fin)], as: UTF8.self)
    }
}

/// La règle complète, pour toutes les écritures.
func platEntier(_ texte: String) -> String {
    var s = texte.sansAccents.lowercased()
    if !s.utf8.allSatisfy({ $0 < 0x80 }) {
        for (de, vers) in [("œ", "oe"), ("æ", "ae"), ("ß", "ss"), ("²", "2"), ("³", "3"), ("½", " 1 2 ")] { s = s.replacingOccurrences(of: de, with: vers) }
    }
    s = s.replacingOccurrences(of: "&", with: " et ").replacingOccurrences(of: "+", with: " plus ")
    return ponctuation.remplacer(s, par: " ").replacingOccurrences(of: " and ", with: " et ").rogne
}

// MARK: - Étiquettes techniques

private struct Sens {
    var q: Qualite?
    var l: Langue?
    var hdr = false
    var hevc = false
    /// Peut aussi être un mot du titre.
    var faible = false
    /// Mot courant : une étiquette seulement s’il est à part.
    var courant = false
}

private let etiquettes: [String: Sens] = {
    var d: [String: Sens] = [:]
    func definir(_ sens: Sens, _ mots: String) { for m in mots.split(separator: " ") { d[String(m)] = sens } }
    definir(Sens(q: .uhd), "4K UHD 2160P 4K+ 4KUHD 3840P")
    definir(Sens(q: .fhd), "FHD 1080P 1080 1080I FULLHD")
    definir(Sens(q: .hd), "HD 720P HDLIGHT HDRIP HDTV HD+")
    definir(Sens(q: .sd), "SD 480P 576P 360P DVDRIP LQ")
    definir(Sens(q: .cam), "HDCAM TELESYNC DVDSCR")
    definir(Sens(q: .cam, faible: true), "CAM TS TC SCREENER")
    definir(Sens(l: .vf), "VF VFF VFQ VFI VF2 TRUEFRENCH")
    definir(Sens(l: .vost), "VOST VOSTFR VOSTF SUBFRENCH STFR SUBFR")
    definir(Sens(l: .multi), "MULTI MULTISUB MULTISUBS")
    definir(Sens(l: .vo, faible: true), "VO VOENG")
    definir(Sens(hdr: true), "HDR HDR10 HDR10+ DOLBYVISION")
    definir(Sens(hevc: true), "HEVC H265 X265")
    definir(Sens(), "H264 X264 AVC AV1 10BIT 8BIT WEBRIP BLURAY BDRIP BRRIP REMUX AC3 EAC3 DDP5.1 DD5.1 DTS AAC ATMOS 5.1 7.1 2.0 50FPS 60FPS FPS HQ BACKUP REPACK PROPER")
    definir(Sens(faible: true), "VIP ALT EXTENDED UNCUT UNRATED IMAX EXCLU")
    definir(Sens(faible: true, courant: true), "RAW WEB NEW DUAL NOUVEAU VOD FILM FILMS MOVIE MOVIES SERIE SERIES TOP")
    return d
}()

/// Plateformes écrites en préfixe : « NF - », « D+ - ».
private let plateformes: Set<String> = ["NF", "NETFLIX", "AMZ", "AMZN", "D+", "DSNP", "A+", "ATV+", "P+", "PMT+", "HMAX", "HBO", "MAX", "SKST", "CR", "HULU", "OSN"]

private let drapeau = Motif(#"([\x{1f1e6}-\x{1f1ff}])([\x{1f1e6}-\x{1f1ff}])"#)
private let exposants = Motif(#"[\u02b0-\u02b8\u02e0-\u02e4\u1d2c-\u1d6a\u1d78\u1d9b-\u1dbf\u2070-\u209c\u2c7c\u2c7d]+"#)
private let pictogrammes = Motif(#"[\u2190-\u21ff\u2300-\u23ff\u2500-\u27bf\u2b00-\u2bff\x{1f000}-\x{1faff}¦•‖]+[\ufe0f\u200d]*"#)
private let invisibles = Motif(#"[\u200b-\u200f\u2028-\u202e\u2060\ufeff\ufe0f]"#)
private let blancs = Motif(#"\s+"#)
private let pointsDeFichier = Motif(#"[._]"#)
private let separateursDeFichier = Motif(#"(?<!\d)[._]|[._](?!\d)|(?<=\d{4})[._]"#)
private let ecritures: [(Motif, String)] = [
    (#"\bfull[ -]?hd\b"#, "FHD"),
    (#"\bultra[ -]?hd\b"#, "UHD"),
    (#"\bdolby[ -]?vision\b"#, "DOLBYVISION"),
    (#"\bdolby[ -]?atmos\b"#, "ATMOS"),
    (#"\bvost[ -]fr\b"#, "VOSTFR"),
    (#"\b(?:multi|dual)[ -]?(?:audio|subs?|lang(?:ues?|uages?)?)\b"#, "MULTI"),
    (#"\bweb[ -]?(?:dl|rip)\b"#, "WEBRIP"),
    (#"\bblu[ -]?ray\b"#, "BLURAY"),
    (#"\bhd[ -]?(?:cam|ts|tc)\b"#, "HDCAM"),
    (#"\bhd[ -]light\b"#, "HDLIGHT"),
    (#"\b([hx])[. ]?(26[45])\b"#, "$1$2"),
].map { (Motif($0.0, sansCasse: true), $0.1) }

private func lettreDrapeau(_ c: String) -> String {
    guard let v = c.unicodeScalars.first?.value, let u = Unicode.Scalar(v - 0x1F1E6 + 65) else { return "" }
    return String(Character(u))
}

private func preparer(_ brut: String) -> String {
    var s = brut
    if !s.utf8.allSatisfy({ $0 < 0x80 }) {
        // Drapeaux : 🇫🇷 → FR|
        s = drapeau.remplacer(s) { " \(lettreDrapeau($0[1] ?? ""))\(lettreDrapeau($0[2] ?? ""))| " }
        // Petites capitales et exposants : ᴴᴰ → HD, ⁴ᴷ → 4K (² et ³ restent : « Alien³ »)
        s = exposants.remplacer(s) { " \($0.tout.decomposedStringWithCompatibilityMapping) " }
        // Barres, puces, étoiles et pictogrammes servent tous de séparateurs
        s = pictogrammes.remplacer(s, par: "|")
        s = invisibles.remplacer(s, par: "")
    }
    s = blancs.remplacer(s, par: " ").rogne
    // Noms de fichiers : Le.Comte.de.Monte-Cristo.2024.1080p
    if !s.contains(" "), pointsDeFichier.tous(s).count >= 2 { s = separateursDeFichier.remplacer(s, par: " ").rogne }
    for (motif, par) in ecritures { s = motif.remplacer(s, par: par) }
    return s
}

/// Range une étiquette connue dans `vers` et dit si elle l’était.
private func ranger(_ mot: String, _ vers: inout Etiquettes, faible: Bool, courant: Bool? = nil) -> Bool {
    guard let sens = etiquettes[mot.uppercased()], sens.courant ? (courant ?? faible) : (faible || !sens.faible) else { return false }
    vers.qualite = vers.qualite ?? sens.q
    vers.langue = vers.langue ?? sens.l
    if sens.hdr { vers.hdr = true }
    if sens.hevc { vers.hevc = true }
    return true
}

private let coupeGroupe = Motif(#"[\s/&,.]+|-(?!yu\b)"#, sansCasse: true)

/// Toutes les étiquettes d’un groupe (« 4K-FR », « FR 4K ») sont-elles connues ? Si oui, elles sont rangées.
private func rangerGroupe(_ groupe: String, _ vers: inout Etiquettes) -> Bool {
    let g = groupe.rogne
    let haut = g.uppercased()
    if plateformes.contains(haut), g == haut { return true }
    let mots = lirePays(g) != nil || etiquettes[haut] != nil ? [g] : coupeGroupe.couper(g).filter { !$0.isEmpty }
    guard !mots.isEmpty else { return false }
    var essai = Etiquettes()
    for mot in mots {
        if let pays = lirePays(mot) { essai.pays = essai.pays ?? pays }
        else if !ranger(mot, &essai, faible: true), !(plateformes.contains(mot) && mots.count > 1) { return false }
    }
    vers.qualite = vers.qualite ?? essai.qualite
    vers.langue = vers.langue ?? essai.langue
    vers.pays = vers.pays ?? essai.pays
    if essai.hdr { vers.hdr = true }
    if essai.hevc { vers.hevc = true }
    return true
}

private let encadreDebut = Motif(#"^(?:\[([^\]]{1,24})\]|\(([^)]{1,24})\)|\{([^}]{1,24})\}|\|\s*([^|]{1,24}?)\s*\|)[\s|:–—\-]*"#)
private let suiviDebut = Motif(#"^\|?\s*([\p{L}\p{N}+\&/ .\-]{1,24}?)\s*(?:\||:|»|>|\s[–—\-]\s)[\s|:–—\-]*"#)
/// « IT: Chapter Two » est un film, pas une chaîne italienne.
private let fauxPrefixe = Motif(#"^\s*IT\s*[:–—\-]+\s*(?:chap|welcome|bienvenue)"#, sansCasse: true)

private func retirerPrefixes(_ depart: String, _ vers: inout Etiquettes) -> String {
    var s = depart
    for _ in 0..<4 {
        if fauxPrefixe.correspond(s) { return s }
        guard let m = encadreDebut.premier(s) ?? suiviDebut.premier(s) else { return s }
        let groupe = m[1] ?? (m.resultat.numberOfRanges > 2 ? m[2] ?? m[3] ?? m[4] : nil) ?? ""
        let reste = m.apres
        if reste.isEmpty || (vers.pays != nil && lirePays(groupe.rogne) != nil) || !rangerGroupe(groupe, &vers) { return s }
        s = reste
    }
    return s
}

private let formeAnnee = Motif(#"^(?:19|20)\d\d$"#)
private let anneeMax = Calendar.current.component(.year, from: Date()) + 1
private func lireAnnee(_ mot: String) -> Int? {
    guard formeAnnee.correspond(mot), let a = Int(mot), a <= anneeMax else { return nil }
    return a
}

private let bordFin = Motif(#"[\s|,;_–—\-]+$"#)
private let deuxPointsFin = Motif(#"\s:$"#)
private let bordDebut = Motif(#"^[\s|,;_–—\-]+"#)
private func rogner(_ s: String) -> String { bordDebut.remplacer(deuxPointsFin.remplacer(bordFin.remplacer(s, par: ""), par: ""), par: "") }

private let finSeparee = Motif(#"\s[|–—\-]\s*[^\s|–—\-]+$|\|\s*[^\s|]+$"#)
private let finEncadree = Motif(#"\s*[\[({]([^\[\](){}]*)[\])}]$"#)
private let finMot = Motif(#"^(.*[\s|])([^\s|]+)$"#)
private let unChiffre = Motif(#"^\d$"#)
private let wonderWoman = Motif(#"wonder woman$"#, sansCasse: true)

private func retirerSuffixes(_ depart: String, _ vers: inout Etiquettes, avecAnnee: Bool) -> (reste: String, annee: Int?) {
    var annee: Int?
    var vue = false
    var s = rogner(depart)
    if s.isEmpty { s = depart }
    while true {
        let separe = finSeparee.correspond(s)
        if let m = finEncadree.premier(s) {
            let contenu = (m[1] ?? "").rogne
            let reste = rogner(m.avant)
            if reste.isEmpty { break }
            if avecAnnee, let an = lireAnnee(contenu) { annee = annee ?? an }
            else if !contenu.isEmpty, !(!avecAnnee && unChiffre.correspond(contenu)), !rangerGroupe(contenu, &vers) { break }
            vue = true
            s = reste
            continue
        }
        guard let f = finMot.premier(s) else { break }
        let reste = rogner(f[1] ?? "")
        let mot = f[2] ?? ""
        if plat(reste).isEmpty { break }
        if avecAnnee, annee == nil, let an = lireAnnee(mot) {
            if !(separe || vue) || wonderWoman.correspond(reste) { break }
            annee = an
        } else if mot == "FR" || mot == "FRENCH" {
            vers.pays = vers.pays ?? "FR"
            if mot == "FRENCH" { vers.langue = vers.langue ?? .vf }
        } else if !ranger(mot, &vers, faible: separe || vue, courant: separe), !(separe && rangerGroupe(mot, &vers)) {
            break
        }
        vue = true
        s = reste
    }
    return (s, annee)
}

// MARK: - Casse

private let petitsMots = Set("de du des le la les et à au aux en un une sur sous dans par pour avec sans ou ne pas que qui of the and in on at to for a an from with or".split(separator: " ").map(String.init))
private let romain = Motif(#"^(?=[IVX])X{0,3}(?:IX|IV|V?I{0,3})$"#)
private let morceaux = Motif(#"[\p{L}\p{N}]+|[^\p{L}\p{N}]+"#)
private let motOuNombre = Motif(#"[\p{L}\p{N}]"#)
private let debutDePhrase = Motif(#"[:(«"]|\s[–—\-]\s"#)
private let chiffre = Motif(#"\d"#)

/// « LE COMTE DE MONTE-CRISTO » → « Le Comte de Monte-Cristo ». Un titre déjà en minuscules n’est pas touché.
private func enTitre(_ s: String) -> String {
    guard s == s.uppercased(), s.filter(\.isLetter).count >= 4 else { return s }
    var debut = true
    let n = s as NSString
    func apostrophe(_ i: Int) -> Bool { i >= 0 && i < n.length && [0x27, 0x2019].contains(n.character(at: i)) }
    return morceaux.remplacer(s) { t in
        let m = t.tout
        guard motOuNombre.correspond(m) else {
            if debutDePhrase.correspond(m) { debut = true }
            return m
        }
        let premier = debut
        debut = false
        let position = t.resultat.range.location
        let longueur = t.resultat.range.length
        if chiffre.correspond(m) || (romain.correspond(m) && position > 0) { return m }
        let bas = m.lowercased()
        let elision = longueur <= 2 && apostrophe(position + longueur)
        if !premier, petitsMots.contains(bas) || (elision && longueur == 1) { return bas }
        // « L’ODYSSÉE » → « l’Odyssée » ; « DON’T » → « Don’t »
        if apostrophe(position - 1), longueur <= 2 { return bas }
        return bas.majusculeInitiale
    }
}

// MARK: - Titres, chaînes, catégories

private let anneeAuMilieu = Motif(#"\s*[(\[]((?:19|20)\d\d)[)\]]"#)
private let barre = Motif(#"\s*\|\s*"#)

public func lireTitre(_ brut: String) -> TitreLu {
    var e = Etiquettes()
    let sansPrefixe = retirerPrefixes(preparer(brut), &e)
    var (s, annee) = retirerSuffixes(sansPrefixe, &e, avecAnnee: true)
    // Année entre parenthèses au milieu : « Blade Runner (1982) (Final Cut) »
    if annee == nil, let m = anneeAuMilieu.premier(s), let an = lireAnnee(m[1] ?? ""), !plat(m.avant + m.apres).isEmpty {
        annee = an
        s = blancs.remplacer(m.avant + " " + m.apres, par: " ")
    }
    var titre = enTitre(barre.remplacer(rogner(s), par: " - "))
    if titre.isEmpty { titre = brut.rogne }
    let cle = plat(titre)
    return TitreLu(titre: titre, annee: annee, etiquettes: e, cle: cle.isEmpty ? titre.lowercased() : cle)
}

private let symboles = #"[#=*~_+•●★☆✪✦◉►▶◄<>|.:\u2500-\u25ff\u2b00-\u2bff–—\-]"#
private let decor = Motif("^\\s*(?:\(symboles)\\s*){2,}[\\s\\S]*(?:\(symboles)\\s*){2,}$|^\\s*(?:\(symboles)\\s*){3,}")

public func cleChaine(_ nom: String, _ pays: String?) -> String {
    let cle = plat(nom).replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "sports", with: "sport")
    return "\(pays ?? ""):\(cle.isEmpty ? nom.lowercased() : cle)"
}

public func lireNomChaine(_ brut: String) -> ChaineLue {
    let separateur = decor.correspond(brut) || plat(brut).isEmpty
    var e = Etiquettes()
    let sansPrefixe = retirerPrefixes(preparer(brut), &e)
    let s = retirerSuffixes(sansPrefixe, &e, avecAnnee: false).reste
    var nom = barre.remplacer(rogner(s), par: " ")
    if nom.isEmpty { nom = brut.rogne }
    return ChaineLue(nom: nom, etiquettes: e, cle: cleChaine(nom, e.pays), separateur: separateur)
}

private let sigles = Set("TNT VIP DC UFC NBA NFL NHL MLB MMA WWE HBO OCS RMC BFM PPV DAZN TV DOM TOM USA UK BBC ITV RTL MBC OSN AMC CNN ESPN NRJ TMC VR XXX LGBT DVD UEFA FIFA".split(separator: " ").map(String.init))
/// Mots que les listes écrivent sans accent, et noms propres.
private let motsConnus: [String: String] = [
    "GENERALISTE": "généralistes", "GENERALISTES": "généralistes", "COMEDIE": "comédie", "COMEDIES": "comédies", "DECOUVERTE": "découverte", "DECOUVERTES": "découvertes",
    "EPOUVANTE": "épouvante", "TELE": "télé", "REALITE": "réalité", "CINEMA": "cinéma", "ANIMES": "animés", "NOEL": "Noël", "NOUVEAUTE": "nouveautés", "NOUVEAUTES": "nouveautés",
    "RECENT": "récents", "RECENTS": "récents", "REGIONS": "régions", "REGIONALES": "régionales", "REGIONAL": "régional", "EVENEMENT": "événements", "EVENEMENTS": "événements",
    "ACTUALITE": "actualités", "ACTUALITES": "actualités", "FEERIQUE": "féerique", "AVENTURES": "aventure", "NETFLIX": "Netflix", "DISNEY": "Disney", "AMAZON": "Amazon",
    "PRIME": "Prime", "APPLE": "Apple", "PARAMOUNT": "Paramount", "HULU": "Hulu", "MARVEL": "Marvel", "CANAL": "Canal", "MAX": "Max", "CRUNCHYROLL": "Crunchyroll",
    "EUROSPORT": "Eurosport", "RAMADAN": "Ramadan", "STAR": "Star", "WARS": "Wars", "BOLLYWOOD": "Bollywood", "ANIMATIONS": "animation",
]
private let types: Set<String> = ["FILM", "FILMS", "MOVIE", "MOVIES", "VOD", "SERIE", "SERIES", "SÉRIE", "SÉRIES", "CHAINE", "CHAINES", "CHAÎNE", "CHAÎNES", "CHANNEL", "CHANNELS"]
/// Une catégorie réservée aux adultes, dans les langues des fournisseurs les plus courants.
private let adulteVu = Motif(#"(?:^|[^\p{L}])(?:x-rated|xxx|adult(?:e|es|s|o|os|a|as|i|en)?|erwachsene[nr]?|volwassenen|yet[iıİ][sş]k[iıİ]n\p{L}*|взросл\p{L}*|للكبار|porn(?:o|os|s)?|[ée]roti(?:c|ca|co|k|que|ques)|playboy|brazzers|hustler|dorcel)(?![\p{L}])|18\s?\+|\+\s?18"#, sansCasse: true)
/// « Young adult » est un genre de romans, et « Adult Swim » une chaîne de dessins animés.
private let pasAdulte = Motif(#"(?:jeunes?|young)\s+adult|adult\s+(?:swim|animation)"#, sansCasse: true)
private let coupeCategorie = Motif(#"\s*[|:\[\](){}»>]+\s*|\s+[–—\-]+\s+"#)
private let codeCourt = Motif(#"^\p{Lu}{2,3}$"#)
private let scienceFiction = Motif(#"\bsci(?:ence)?[ -]?fi(?:ction)?\b"#, sansCasse: true)
private let beinSports = Motif(#"^beIN sports?"#, sansCasse: true)
private let apresTiret = Motif(#" - \p{L}"#)

/// `pays: false` : le préfixe est déjà retiré, et plus aucun mot n’est pris pour un pays.
public func lireNomCategorie(_ brut: String, pays lisPays: Bool = true) -> CategorieLue {
    var e = Etiquettes()
    let adulte = adulteVu.correspond(brut) && !pasAdulte.correspond(brut)
    var gardes: [String] = []
    var type = ""
    let segments = coupeCategorie.couper(preparer(brut)).filter { !$0.isEmpty }
    for (i, segment) in segments.enumerated() {
        if lisPays, segments.count > 1, let pays = lirePays(segment) {
            e.pays = e.pays ?? pays
            continue
        }
        let mots = segment.split(separator: " ").map(String.init)
        var reste: [String] = []
        for (j, mot) in mots.enumerated() {
            let haut = mot.uppercased()
            if types.contains(haut) {
                if type.isEmpty { type = haut }
                continue
            }
            if lisPays, mots.count > 1, j == 0 || j == mots.count - 1, codeCourt.correspond(mot), let pays = lirePays(mot) {
                e.pays = e.pays ?? pays
                continue
            }
            if let sens = etiquettes[haut], !sens.faible, ranger(mot, &e, faible: false) { continue }
            reste.append(mot)
        }
        let texte = reste.joined(separator: " ")
        if !reste.isEmpty, !(i > 0 && plat(texte).isEmpty) { gardes.append(texte) }
    }
    var nom = gardes.joined(separator: " - ")
    if plat(nom).isEmpty {
        if e.langue == .vost { nom = "VOST" }
        else if e.qualite == .uhd { nom = "En 4K" }
        else if !type.isEmpty { nom = type.hasPrefix("S") ? "Séries" : type.hasPrefix("CH") ? "Chaînes" : "Films" }
        else if segments.count != 1, let pays = e.pays { nom = nomPays(pays) }
        else { nom = brut.rogne }
    } else {
        nom = mettreEnForme(nom)
    }
    let cle = plat(nom).split(separator: " ").map { $0.count > 3 && $0.hasSuffix("s") ? String($0.dropLast()) : String($0) }.joined(separator: " ")
    return CategorieLue(nom: nom, etiquettes: e, cle: "\(e.pays ?? ""):\(cle)", adulte: adulte)
}

/// « SCIENCE FICTION » devient « Science-fiction » ; les sigles et les marques gardent leur écriture.
func mettreEnForme(_ brut: String) -> String {
    var nom = brut
    nom = nom.split(separator: " ", omittingEmptySubsequences: false).map { bout -> String in
        let mot = String(bout)
        let haut = mot.uppercased().sansAccents
        if haut == "BEIN" { return "beIN" }
        let enCapitales = mot == mot.uppercased()
        if let connu = motsConnus[haut], enCapitales || connu != connu.lowercased() { return connu }
        return !enCapitales || sigles.contains(haut) || chiffre.correspond(mot) ? mot : mot.lowercased()
    }.joined(separator: " ")
    nom = scienceFiction.remplacer(nom, par: "science-fiction")
    nom = beinSports.remplacer(nom, par: "beIN Sports")
    nom = apresTiret.remplacer(nom) { $0.tout.uppercased() }
    if !nom.hasPrefix("beIN") { nom = nom.majusculeInitiale }
    return nom
}
