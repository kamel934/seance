import Foundation

/// Une expression régulière prête à l’emploi. `NSRegularExpression` est immuable : elle se partage sans risque.
struct Motif: @unchecked Sendable {
    private let forme: NSRegularExpression

    init(_ motif: String, sansCasse: Bool = false) {
        forme = try! NSRegularExpression(pattern: motif, options: sansCasse ? [.caseInsensitive] : [])
    }

    struct Trouve {
        let texte: NSString
        let resultat: NSTextCheckingResult

        var tout: String { texte.substring(with: resultat.range) }
        var avant: String { texte.substring(to: resultat.range.location) }
        var apres: String { texte.substring(from: NSMaxRange(resultat.range)) }
        subscript(_ i: Int) -> String? {
            let r = resultat.range(at: i)
            return r.location == NSNotFound ? nil : texte.substring(with: r)
        }
    }

    private func etendue(_ s: NSString) -> NSRange { NSRange(location: 0, length: s.length) }

    func premier(_ s: String) -> Trouve? {
        let n = s as NSString
        return forme.firstMatch(in: s, range: etendue(n)).map { Trouve(texte: n, resultat: $0) }
    }

    func tous(_ s: String) -> [Trouve] {
        let n = s as NSString
        return forme.matches(in: s, range: etendue(n)).map { Trouve(texte: n, resultat: $0) }
    }

    func correspond(_ s: String) -> Bool { forme.firstMatch(in: s, range: etendue(s as NSString)) != nil }

    /// `par` suit la syntaxe des modèles : `$1` désigne un groupe.
    func remplacer(_ s: String, par: String) -> String {
        forme.stringByReplacingMatches(in: s, range: etendue(s as NSString), withTemplate: par)
    }

    func remplacer(_ s: String, _ par: (Trouve) -> String) -> String {
        let trouves = tous(s)
        guard !trouves.isEmpty else { return s }
        let n = s as NSString
        var sortie = ""
        var fin = 0
        for t in trouves {
            sortie += n.substring(with: NSRange(location: fin, length: t.resultat.range.location - fin)) + par(t)
            fin = NSMaxRange(t.resultat.range)
        }
        return sortie + n.substring(from: fin)
    }

    /// Les morceaux entre les séparateurs, y compris les vides.
    func couper(_ s: String) -> [String] {
        let n = s as NSString
        var morceaux: [String] = []
        var fin = 0
        for t in tous(s) {
            morceaux.append(n.substring(with: NSRange(location: fin, length: t.resultat.range.location - fin)))
            fin = NSMaxRange(t.resultat.range)
        }
        morceaux.append(n.substring(from: fin))
        return morceaux
    }
}

extension String {
    var rogne: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Lettres sans leurs accents.
    var sansAccents: String {
        String(String.UnicodeScalarView(decomposedStringWithCanonicalMapping.unicodeScalars.filter { !(0x300...0x36F).contains($0.value) }))
    }
    var majusculeInitiale: String { prefix(1).uppercased() + dropFirst() }
}
