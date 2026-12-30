import Foundation

// La langue des voix et des sous-titres : comment la nommer, et laquelle mettre sans rien demander.

/// Dans l’ordre où on les propose ; le premier code est celui que l’on garde.
private let nomsLangues: [(codes: [String], nom: String)] = [
    (["fr", "fre", "fra"], "Français"), (["en", "eng"], "Anglais"), (["ar", "ara"], "Arabe"), (["es", "spa"], "Espagnol"), (["de", "ger", "deu"], "Allemand"),
    (["it", "ita"], "Italien"), (["pt", "por"], "Portugais"), (["nl", "dut", "nld"], "Néerlandais"), (["tr", "tur"], "Turc"), (["ru", "rus"], "Russe"),
    (["pl", "pol"], "Polonais"), (["ja", "jpn"], "Japonais"), (["ko", "kor"], "Coréen"), (["zh", "chi", "zho"], "Chinois"), (["hi", "hin"], "Hindi"),
    (["ro", "rum", "ron"], "Roumain"), (["el", "gre", "ell"], "Grec"), (["he", "heb"], "Hébreu"), (["sv", "swe"], "Suédois"), (["da", "dan"], "Danois"),
    (["no", "nor", "nb", "nob"], "Norvégien"), (["fi", "fin"], "Finnois"), (["cs", "cze", "ces"], "Tchèque"), (["hu", "hun"], "Hongrois"),
]
/// Ce que la télévision écrit à la place d’une langue.
private let sansLangue = ["qaa": "Version originale", "qad": "Audiodescription"]
/// Ces codes-là ne disent rien de ce que l’on entend.
private let muets: Set<String> = ["", "und", "mul", "mis", "zxx", "unk"]

private func codeCourt(_ c: String) -> String { c.lowercased().split(whereSeparator: { "-_".contains($0) }).first.map(String.init) ?? "" }
private func langueDe(_ c: String) -> (codes: [String], nom: String)? { nomsLangues.first { $0.codes.contains(codeCourt(c)) } }

/// Les langues que l’on peut vouloir pour toutes les vidéos.
public let languesProposees: [(code: String, nom: String)] = nomsLangues.map { ($0.codes[0], $0.nom) }
/// « Français », quelle que soit la façon d’écrire son code.
public func nomLangue(_ code: String) -> String? { langueDe(code)?.nom ?? sansLangue[codeCourt(code)] }
/// La première langue de l’iPhone que l’on sait proposer.
public func langueProposee(_ preferees: [String]) -> String? { preferees.lazy.compactMap { langueDe($0)?.codes[0] }.first }

/// Noms que les fichiers répètent en anglais ou en code, sans rien apprendre de plus. « VFQ » ou « SDH », eux, disent quelque chose.
private let repete = Motif(#"^(?:(?!(?:sdh|cc|ad|vo|vf[fiq])\b)[a-z]{2,3}|french|english|arabic|spanish|german|italian|portuguese|dutch|turkish|russian|polish|japanese|korean|chinese|hindi|romanian|greek|hebrew|swedish|danish|norwegian|finnish|czech|hungarian|fran[cç]ais|anglais|arabe|espagnol|allemand|italien|portugais|n[ée]erlandais|turc|russe|polonais|japonais|unknown|undefined|track ?\d*|piste ?\d*)(?: ?\([a-z \-]+\))?$"#, sansCasse: true)

/// Nom d’une piste audio ou de sous-titres : « Français », « Français, VFF Atmos », « Piste 3 ».
public func nomLangue(_ code: String, _ nom: String, _ numero: Int) -> String {
    let n = nom.rogne
    let l = [nomLangue(code), n.isEmpty || repete.correspond(n) ? nil : n].compactMap { $0 }
    return !l.isEmpty ? l.joined(separator: ", ") : n.isEmpty ? "Piste \(numero)" : n
}

/// Vrai si une piste est dans la langue voulue, quelle que soit la façon d’écrire son code.
public func dansLaLangue(_ code: String, _ voulue: String) -> Bool { codeCourt(code) == codeCourt(voulue) || (langueDe(code) != nil && langueDe(code)?.nom == langueDe(voulue)?.nom) }

// MARK: - Ce que l’on veut entendre et lire

/// Les langues voulues : pour toutes les vidéos, ou choisies à la main pour une seule.
public struct Langues: Codable, Sendable, Equatable {
    public enum Textes: Codable, Sendable, Hashable {
        /// Quand la voix est dans une autre langue que la sienne.
        case siBesoin
        case sans, langue(String)
    }
    /// Absente : la voix que propose la vidéo.
    public var audio: String?
    public var textes: Textes?
    /// Celle que l’on lit : sans voix voulue, c’est elle qui dit s’il faut des sous-titres.
    public var lue: String?
    /// Le nom exact des pistes choisies à la main : deux peuvent être dans la même langue.
    public var nomAudio: String?, nomTextes: String?

    public init(audio: String? = nil, textes: Textes? = nil, lue: String? = nil) { (self.audio, self.textes, self.lue) = (audio, textes, lue) }
}

private let forcee = Motif(#"\b(?:forc[ée]e?s?|forced|comment(?:aires?|ary))\b"#, sansCasse: true)
private let adaptee = Motif(#"\b(?:sdh|cc|sourds|malentendants?|malvoyants?|hearing|audio ?-?description|descriptive|ad)\b"#, sansCasse: true)

extension [Piste] {
    /// La piste à mettre pour cette langue : celle de ce nom, sinon une ordinaire, avant celles pour malentendants, commentées ou forcées. À égalité, celle qui passe déjà.
    func choisir(_ langue: String, nom: String? = nil) -> Piste? {
        if let nom, let p = first(where: { $0.nom == nom }) { return p }
        if langue.isEmpty { return nil }
        func rang(_ p: Piste) -> (Int, Int) { (forcee.correspond(p.nom) ? 2 : adaptee.correspond(p.nom) ? 1 : 0, p.active ? 0 : 1) }
        return filter { dansLaLangue($0.langue, langue) }.min { rang($0) < rang($1) }
    }
}

/// Le code que les fournisseurs mettent devant un film dans cette langue. Le français n’y est pas : ses versions passent toujours les premières.
private let paysDe: [String: Set<String>] = [
    "en": ["EN", "UK", "US", "AU", "IE"], "ar": ["AR", "MA", "DZ", "TN", "EG", "LB", "KSA", "UAE", "QA", "IQ", "SY"], "es": ["ES", "LAT", "MX"], "de": ["DE", "AT"], "it": ["IT"], "pt": ["PT", "BR"], "nl": ["NL"], "tr": ["TR"],
    "ru": ["RU"], "pl": ["PL"], "ja": ["JP"], "ko": ["KR"], "zh": ["CN"], "hi": ["IN"], "ro": ["RO"], "el": ["GR"], "he": ["IL"], "sv": ["SE"], "da": ["DK"], "no": ["NO"], "fi": ["FI"], "cs": ["CZ"], "hu": ["HU"],
]

extension [Version] {
    /// Un même film existe souvent en plusieurs versions : celle de la langue voulue. `nil` : aucune ne le dit, ou elle est déjà la première.
    public func parlant(_ langue: String?) -> Version? {
        guard let pays = langue.flatMap({ langueDe($0) }).flatMap({ paysDe[$0.codes[0]] }) else { return nil }
        func parle(_ v: Version) -> Bool { v.langue != .vf && v.langue != .vost && v.pays.map { pays.contains($0) } == true }
        // « Plusieurs langues » la contient sans doute.
        guard let v = first(where: parle) ?? first(where: { $0.langue == .multi }), v != first else { return nil }
        return v
    }
}

/// Met d’office les langues voulues dans une vidéo, tant que l’on n’y a pas touché.
struct MiseEnLangue {
    /// Choisis à la main depuis que la vidéo est là : on n’y revient plus.
    var audioChoisi = false, textesChoisis = false
    private var audioDemande: String?
    private var textesDemandes: String??

    /// Ce qu’il faut demander au lecteur ; `textes` à l’intérieur de `nil` : les retirer.
    /// Les pistes arrivent parfois une à une, et un lecteur peut ne pas obéir : rien n’est demandé deux fois de suite.
    mutating func regler(audio: [Piste], sousTitres: [Piste], voulues: Langues, choisies: Langues) -> (audio: String?, textes: String??) {
        var r: (audio: String?, textes: String??) = (nil, nil)
        let voix = audioChoisi ? nil : choisies.audio.flatMap { audio.choisir($0, nom: choisies.nomAudio) } ?? voulues.audio.flatMap { audio.choisir($0) }
        if let voix, !voix.active, audioDemande != voix.id { (audioDemande, r.audio) = (voix.id, voix.id) }
        if textesChoisis { return r }
        guard let t = textes(sousTitres, avec: voix ?? audio.first(where: \.active), voulues, choisies), t != sousTitres.first(where: \.active)?.id, textesDemandes != .some(t) else { return r }
        (textesDemandes, r.textes) = (.some(t), .some(t))
        return r
    }

    /// `nil` : laisser ce qu’il y a.
    private func textes(_ l: [Piste], avec voix: Piste?, _ voulues: Langues, _ choisies: Langues) -> String?? {
        if case .sans = choisies.textes { return .some(nil) }
        if case let .langue(v) = choisies.textes, let p = l.choisir(v, nom: choisies.nomTextes) { return .some(p.id) }
        switch voulues.textes {
        case nil: return nil
        case .sans: return .some(nil)
        case let .langue(v): return l.choisir(v).map { .some($0.id) }
        case .siBesoin:
            guard let v = voulues.audio ?? voulues.lue, let voix, !muets.contains(codeCourt(voix.langue)) else { return nil }
            if !dansLaLangue(voix.langue, v) { return l.choisir(v).map { .some($0.id) } }
            // Des sous-titres forcés ne traduisent que ce qui est dit dans une autre langue.
            return l.contains { $0.active && !forcee.correspond($0.nom) } ? .some(nil) : nil
        }
    }
}
