import Foundation

private let video = Motif(#"\.(mp4|mkv|avi|m4v|mov|wmv|flv|mpe?g|webm|3gp|divx|vob)$"#)
private let formesEpisode = [
    #"^(.*?)[\s._|:–—\-]*\bS(\d{1,2})[\s._:\-]*E(?:P(?:ISODE)?)?[\s._\-]*(\d{1,4})\b[\s._:|–—\-]*(.*)$"#,
    #"^(.*?)[\s._|:–—\-]*\bSaison\s*(\d{1,2})\b\D{0,6}[ÉE]p(?:isode)?s?[\s.]*(\d{1,4})\b[\s._:|–—\-]*(.*)$"#,
    #"^(.*?)[\s._|:–—\-]+(\d{1,2})x(\d{2,3})\b[\s._:|–—\-]*(.*)$"#,
].map { Motif($0, sansCasse: true) }
private let attribut = Motif(#"([\w-]+)=(?:"([^"]*)"|([^\s",]+))"#)
private let optionVlc = Motif(#"http-(user-agent|referrer|origin)=(.*)$"#, sansCasse: true)
private let uneAdresse = Motif(#"^[a-z][a-z0-9+.\-]*://"#, sansCasse: true)
private let extension_ = Motif(#"\.([a-z0-9]{2,5})$"#)
private let dossierFilms = Motif(#"/movies?/"#)
private let dossierVod = Motif(#"/(movies?|vod)/"#)
private let typeSerie = Motif(#"^(serie|tvshow)"#)
private let typeFilm = Motif(#"^(movie|film|vod)"#)
private let numeroFlux = Motif(#"/(\d{1,12})\.\w+$"#)

private func lireEpisode(_ nom: String) -> (serie: String, saison: Int, numero: Int, titre: String?)? {
    for forme in formesEpisode {
        guard let m = forme.premier(nom), let serie = m[1]?.rogne, !serie.isEmpty else { continue }
        let titre = m[4]?.rogne ?? ""
        return (serie, Int(m[2] ?? "") ?? 1, Int(m[3] ?? "") ?? 0, titre.isEmpty ? nil : titre)
    }
    return nil
}

private func decoder(_ s: String) -> String { s.removingPercentEncoding ?? s }

private func lireAttributs(_ ligne: String) -> (attributs: [String: String], nom: String) {
    var attributs: [String: String] = [:]
    var fin = 0
    for m in attribut.tous(ligne) {
        attributs[(m[1] ?? "").lowercased()] = (m[2] ?? m[3] ?? "").rogne
        if m[2] != nil { fin = NSMaxRange(m.resultat.range) }
    }
    let reste = (ligne as NSString).substring(from: fin)
    return (attributs, reste.firstIndex(of: ",").map { String(reste[reste.index(after: $0)...]).rogne } ?? "")
}

/// Lecture d’une liste M3U, ligne par ligne : certaines dépassent cent mégaoctets.
struct LecteurM3U {
    private var brut = Brut()
    private var categories: Set<String> = []
    private var series: [String: Int] = [:]
    private var courant: (attributs: [String: String], nom: String)?
    private var groupe: String?
    private var entetes: [String: String] = [:]
    /// Nombre d’entrées déjà lues, pour l’affichage de l’avancement.
    private(set) var lues = 0

    func terminer() -> Brut { brut }

    mutating func ligne(_ brute: String) {
        let l = brute.replacingOccurrences(of: "\u{feff}", with: "").rogne
        if l.isEmpty { return }
        if l.hasPrefix("#") { return directive(l) }
        guard uneAdresse.correspond(l) else { return }
        // Adresse suivie d’en-têtes, à la mode de Kodi : http://…|User-Agent=…&Referer=…
        let bouts = l.split(separator: "|", maxSplits: 1).map(String.init)
        for paire in bouts.count > 1 ? bouts[1].components(separatedBy: "&") : [] {
            let p = paire.components(separatedBy: "=")
            if p.count > 1, !p[0].isEmpty, !p[1].isEmpty { entetes[p[0]] = decoder(p[1]) }
        }
        let adresse = bouts[0]
        let a = courant?.attributs ?? [:]
        let nom = [courant?.nom, a["tvg-name"]].compactMap { $0 }.first { !$0.isEmpty } ?? decoder(adresse.components(separatedBy: "?")[0].components(separatedBy: "/").last ?? adresse)
        ranger(adresse, nom, a)
        courant = nil
        groupe = nil
        entetes = [:]
    }

    private mutating func directive(_ l: String) {
        let haut = l.prefix(11).uppercased()
        let apres = l.firstIndex(of: ":").map { String(l[l.index(after: $0)...]) } ?? l
        if haut.hasPrefix("#EXTINF") { courant = lireAttributs(apres) }
        else if haut.hasPrefix("#EXTGRP") { groupe = apres.rogne }
        else if haut.hasPrefix("#EXTVLCOPT") {
            guard let m = optionVlc.premier(l), let nom = m[1] else { return }
            entetes[["user-agent": "User-Agent", "referrer": "Referer", "origin": "Origin"][nom.lowercased()] ?? nom] = (m[2] ?? "").rogne
        } else if haut.hasPrefix("#EXTM3U") {
            let a = lireAttributs(l).attributs
            for cle in ["url-tvg", "x-tvg-url", "tvg-url"] {
                for g in (a[cle] ?? "").components(separatedBy: ",").map(\.rogne) where g.lowercased().hasPrefix("http") && !brut.guides.contains(g) { brut.guides.append(g) }
            }
        }
    }

    private mutating func ranger(_ adresse: String, _ nom: String, _ a: [String: String]) {
        func lire(_ cles: String...) -> String? { cles.lazy.compactMap { a[$0] }.first { !$0.isEmpty } }
        lues += 1
        let chemin = adresse.components(separatedBy: "?")[0].lowercased()
        let type = (a["tvg-type"] ?? a["type"] ?? "").lowercased()
        let episode = lireEpisode(nom)
        let genre: Genre = if chemin.contains("/series/") || typeSerie.correspond(type) || (episode != nil && (video.correspond(chemin) || dossierFilms.correspond(chemin))) { .series }
        else if dossierVod.correspond(chemin) || video.correspond(chemin) || typeFilm.correspond(type) { .films }
        else { .direct }
        let groupes = (lire("group-title") ?? groupe ?? "").components(separatedBy: ";").map(\.rogne).filter { !$0.isEmpty }
        for g in groupes where categories.insert("\(genre.rawValue):\(g)").inserted { brut.categories.append((genre, g, g)) }
        let image = lire("tvg-logo", "logo")
        // Sans date d’ajout, le numéro du flux en tient lieu : les plus grands sont les plus récents.
        let ajout = numeroFlux.premier(chemin)?[1].flatMap(Double.init) ?? Double(lues)
        let acces = AccesFlux(adresse: adresse, ext: extension_.premier(chemin)?[1], entetes: entetes.isEmpty ? nil : entetes)
        switch genre {
        case .direct:
            let rejeu = lire("catchup-days", "tvg-rec", "timeshift").flatMap(Int.init) ?? 0
            brut.chaines.append(ChaineBrute(nom: nom, logo: image, epg: lire("tvg-id"), rejeu: rejeu > 0 ? rejeu : nil, categories: groupes, acces: acces))
        case .films:
            brut.films.append(OeuvreBrute(nom: nom, affiche: image, ajout: ajout, categories: groupes, acces: acces))
        case .series:
            let e = episode ?? (nom, 1, 0, nil)
            let i = series[e.serie] ?? brut.series.count
            if series[e.serie] == nil {
                series[e.serie] = i
                brut.series.append(OeuvreBrute(nom: e.serie, affiche: image, episodes: []))
            }
            brut.series[i].ajout = max(brut.series[i].ajout, ajout)
            for g in groupes where !brut.series[i].categories.contains(g) { brut.series[i].categories.append(g) }
            let numero = e.numero > 0 ? e.numero : (brut.series[i].episodes?.count ?? 0) + 1
            brut.series[i].episodes?.append(EpisodeBrut(saison: e.saison, numero: numero, titre: e.titre, image: image, acces: acces))
        }
    }
}

func lireM3U(_ texte: String) -> Brut {
    var lecteur = LecteurM3U()
    texte.enumerateLines { l, _ in lecteur.ligne(l) }
    return lecteur.terminer()
}
