import AVFoundation
import SwiftUI
import VelvoCoeur

/// Tout ce qui se regarde passe par ici : sur l’iPhone, ou sur la télé quand elle est reliée.
@Observable final class Lecture {
    @ObservationIgnored private unowned let modele: Modele
    @ObservationIgnored private(set) lazy var seance = Seance(.init(
        pilote: { [unowned self] in $0 == .apple ? apple : vlc },
        essais: { [unowned self] in essais($0) },
        sonder: { await Reseau().sonder($0.adresse, entetes: $0.entetes) },
        noter: { [unowned self] in modele.prefs.noter($0, $1, $2) },
        langues: { [unowned self] in modele.prefs.languesLecture },
        retenir: { [unowned self] in modele.prefs.languesLecture = $0 }))
    @ObservationIgnored private(set) lazy var tele = Tele(.init(
        lien: lien,
        essais: { [unowned self] in essaisTele($0, modele.sources) },
        noter: { [unowned self] in modele.prefs.noter($0, $1, $2) },
        suivant: { [unowned self] in modele.mediaSuivant($0) },
        retrouver: { [unowned self] in await modele.media(cle: $0) }))
    @ObservationIgnored private(set) lazy var apple = PiloteApple { [unowned self] in seance.signaler($0) }
    @ObservationIgnored private(set) lazy var vlc = PiloteVLC { [unowned self] in seance.signaler($0) }
    @ObservationIgnored private(set) lazy var lien = LienGoogle { [unowned self] in tele.signaler($0) }
    @ObservationIgnored private(set) lazy var ecranVerrouille = EcranVerrouille(self)

    /// Le lecteur couvre l’écran.
    var pleinEcran = false
    /// La télécommande de la télé est ouverte.
    var telecommande = false
    /// Les chaînes entre lesquelles on zappe.
    private(set) var groupe = Groupe.toutes

    init(_ m: Modele) { modele = m }

    // MARK: Lancer

    func lancer(_ m: Media) {
        // Un seul écran par abonnement, le plus souvent : ce que l’on choisit part directement sur la télé.
        if tele.connexion != .aucune {
            seance.fermer()
            tele.envoyer(m)
            telecommande = true
            return
        }
        ecranVerrouille.activer()
        if !m.memeLecture(seance.media) || seance.phase == .panne || seance.phase == .repos { seance.ouvrir(m) }
        pleinEcran = true
    }

    func chaine(_ c: Chaine, dans g: Groupe) {
        groupe = g
        modele.prefs.groupe = g
        modele.prefs.derniereChaine = c.id
        modele.guide.demander(c)
        lancer(modele.media(c))
    }

    /// Ce que l’on voit, ou ce qui passe sur la télé.
    var media: Media? { tele.connexion == .faite ? tele.media : seance.media }
    var chaineEnCours: Chaine? { media.flatMap { $0.genre == .direct ? modele.etalage.chaine(String($0.cle.dropFirst(7))) : nil } }

    /// Chaîne suivante (1) ou précédente (-1).
    func zapper(_ pas: Int) {
        guard let c = chaineEnCours else { return }
        var l = modele.chaines(groupe)
        if !l.contains(where: { $0.id == c.id }) { l = modele.chaines(.toutes) }
        if let v = l.voisine(de: c.id, pas), v.id != c.id { chaine(v, dans: groupe) }
    }

    /// Reprend un film, ou un épisode dont il faut parfois demander la liste.
    func reprendre(_ r: Repere) async { if let m = await modele.media(cle: r.cle) { lancer(m) } }

    var suivant: Media? { seance.media.flatMap(modele.mediaSuivant) }
    func passerAuSuivant() { if let m = suivant { lancer(m) } }

    /// Referme le lecteur ; l’image peut continuer dans sa petite fenêtre.
    func fermer() {
        pleinEcran = false
        if !apple.enPetit, !vlc.enPetit {
            seance.fermer()
            ecranVerrouille.eteindre()
        }
    }

    // MARK: Télé

    func versTele(_ a: Appareil) {
        var m = seance.media
        if seance.phase != .fin, m?.genre != .direct { m?.depart = seance.position }
        seance.fermer()
        ecranVerrouille.eteindre()
        pleinEcran = false
        tele.connecter(a, m)
        telecommande = true
    }

    /// Rend l’image à l’iPhone, au même endroit.
    func quitterTele(continuer: Bool) {
        let m = tele.quitter()
        telecommande = false
        if continuer, let m { lancer(m) }
    }

    // MARK: Adresses

    private func essais(_ m: Media) -> [Essai] {
        if let t = telechargements(m) { return t }
        // Un programme à revoir : le même existe en un seul fichier, que VLC sait lire.
        if let a = m.adresse {
            let v = m.versions.first
            return [Essai(adresse: a, moteur: .apple, hls: true, entetes: v?.entetes ?? [:], version: v), Essai(adresse: String(a.dropLast(4)) + "ts", moteur: .vlc, hls: false, entetes: v?.entetes ?? [:], version: v)]
        }
        return VelvoCoeur.essais(m.genre, m.versions, modele.sources, choisie: m.choisie)
    }

    /// Gardé sur l’iPhone : ni réseau, ni abonnement.
    private func telechargements(_ m: Media) -> [Essai]? {
        guard let t = modele.telechargements.file.trouver(m.cle), t.convient(m.choisie) else { return nil }
        let a = modele.telechargements.magasin.adresse(t.fichier).absoluteString
        let ici = (luParApple(t.ext) ? [Essai(adresse: a, moteur: .apple, hls: false, version: t.version)] : []) + [Essai(adresse: a, moteur: .vlc, hls: false, version: t.version)]
        return ici + VelvoCoeur.essais(m.genre, m.versions, modele.sources, choisie: m.choisie)
    }
}

extension Preferences {
    func noter(_ m: Media, _ position: Double, _ duree: Double) {
        guard let r = m.repere else { return }
        avancements.noter(r, position, duree, date: Date(), suivant: m.suivant)
    }
}
