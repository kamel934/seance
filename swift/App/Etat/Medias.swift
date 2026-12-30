import Foundation
import VelvoCoeur

/// « S2 É4, Le retour »
func nomEpisode(_ saison: Int, _ numero: Int, _ titre: String?) -> String { ["S\(saison) É\(numero)", titre].compactMap { $0 }.joined(separator: ", ") }

/// De la fiche à la vidéo : tout ce qu’il faut savoir pour lancer une chaîne, un film ou un épisode.
extension Modele {
    /// La version choisie à la main pour ce titre, si le fournisseur la propose encore ; sinon, celle de la langue voulue partout.
    func versionChoisie(_ cle: String, _ l: [Version]) -> Version? { prefs.versions[cle].flatMap(l.retrouver) ?? l.parlant(prefs.langues.audio) }

    private func depart(_ r: Repere) -> Double { prefs.avancements[r.cle].flatMap { $0.vu ? nil : $0.position } ?? 0 }

    func media(_ c: Chaine) -> Media {
        Media(cle: "direct:\(c.id)", genre: .direct, titre: c.nom, image: c.logo, versions: c.versions, choisie: versionChoisie("direct:\(c.id)", c.versions))
    }

    func media(film f: Oeuvre) -> Media {
        let cle = "film:\(f.id)", r = Repere(genre: .film, id: f.id, titre: f.titre, image: fiches[.films, f]?.fiche.fond ?? f.fond ?? f.affiche)
        return Media(cle: cle, genre: .film, titre: f.titre, image: f.affiche, versions: f.versions, choisie: versionChoisie(cle, f.versions), depart: depart(r), repere: r)
    }

    func media(serie s: Oeuvre, _ episodes: [Episode], saison: Int, numero: Int) -> Media? {
        guard let i = episodes.firstIndex(where: { $0.saison == saison && $0.numero == numero }) else { return nil }
        let fond = s.fond ?? fiches[.series, s]?.fiche.fond
        func repere(_ e: Episode) -> Repere { Repere(genre: .episode, id: s.id, titre: s.titre, image: e.image ?? fond ?? s.affiche, saison: e.saison, numero: e.numero, titreEpisode: e.titre) }
        let e = episodes[i], r = repere(e)
        return Media(cle: r.cle, genre: .episode, titre: s.titre, sousTitre: nomEpisode(e.saison, e.numero, e.titre), image: r.image, versions: e.versions, choisie: versionChoisie("serie:\(s.id)", e.versions),
                     depart: depart(r), repere: r, suivant: i + 1 < episodes.count ? repere(episodes[i + 1]) : nil)
    }

    /// L’épisode d’après, prêt à être lancé.
    func mediaSuivant(_ m: Media) -> Media? {
        guard let r = m.suivant else { return nil }
        if let s = etalage.oeuvre(.series, r.id), let x = media(serie: s, fiches[.series, s]?.episodes ?? [], saison: r.saison ?? 0, numero: r.numero ?? 0) { return x }
        return telechargements.media(r.cle)
    }

    /// La vidéo que désigne cette clé, en chargeant s’il le faut les épisodes de la série.
    func media(cle: String) async -> Media? {
        // La télé répond parfois avant que l’iPhone ait relu son catalogue.
        for _ in 0..<60 where !ouvert { try? await Task.sleep(for: .milliseconds(250)) }
        let p = cle.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard p.count > 1 else { return nil }
        switch p[0] {
        case "direct": return etalage.chaine(p[1...].joined(separator: ":")).map { media($0) }
        case "film": if let f = etalage.oeuvre(.films, p[1...].joined(separator: ":")) { return media(film: f) }
        case "serie" where p.count > 3:
            if let s = etalage.oeuvre(.series, p[1..<(p.count - 2)].joined(separator: ":")), let x = media(serie: s, await fiches.charger(.series, s).episodes, saison: Int(p[p.count - 2]) ?? 0, numero: Int(p[p.count - 1]) ?? 0) { return x }
        default: break
        }
        return telechargements.media(cle)
    }

    /// Un programme passé, chez un fournisseur qui garde ses chaînes.
    func media(rejeu p: Programme, _ adresse: String, sur c: Chaine) -> Media {
        Media(cle: "rejeu:\(c.id)@\(Int(p.debut.timeIntervalSince1970))", genre: .rejeu, titre: p.titre, sousTitre: "\(c.nom), \(Temps.jour(p.debut).lowercased()) à \(Temps.heure(p.debut))", image: c.logo, versions: Array(c.versions.prefix(1)), adresse: adresse)
    }
}
