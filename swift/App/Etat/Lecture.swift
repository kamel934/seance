import AVFoundation
import SwiftUI
import VelvoCoeur

/// Tout ce qui se regarde passe par ici : sur l’iPhone, ou sur la télé quand elle est reliée.
@Observable final class Lecture {
    @ObservationIgnored private unowned let modele: Modele
    @ObservationIgnored private(set) lazy var seance: Seance = creerSeance()
    @ObservationIgnored private(set) lazy var tele: Tele = creerTele()
    @ObservationIgnored private(set) lazy var apple: PiloteApple = PiloteApple { [unowned self] in entendre($0) }
    @ObservationIgnored private(set) lazy var vlc: PiloteVLC = PiloteVLC { [unowned self] in entendre($0) }
    @ObservationIgnored private(set) lazy var lien: LienGoogle = LienGoogle { [unowned self] in tele.signaler($0) }
    @ObservationIgnored private(set) lazy var ecranVerrouille: EcranVerrouille = EcranVerrouille(self)
    @ObservationIgnored private var derangements: Derangements?

    /// Le lecteur couvre l’écran.
    private(set) var pleinEcran = false
    /// Debout, on l’a tiré vers le bas : la vidéo continue dans une barre, et l’appli est libre.
    private(set) var reduit = false
    /// Où il se dessine, en grand ou dans sa barre. Il s’efface là où il est : arrêtée en bas, la vidéo ne remonte pas.
    private(set) var enBas = false
    /// Il cache les pages depuis un moment : elles n’ont plus à se dessiner.
    private(set) var couvre = false
    @ObservationIgnored private var couverture: Task<Void, Never>?
    /// On vient de demander la petite fenêtre, qui met un instant à s’ouvrir.
    @ObservationIgnored private(set) var rapetisse = false
    /// Il s’en va : il n’en reste que du noir, le temps que l’écran se redresse.
    private(set) var sEnVa = false
    /// Couché sur tout l’écran ; sinon debout, avec la suite sous l’image.
    private(set) var couche = true
    /// Debout, il monte du bas de l’écran, et l’image attend qu’il soit en place : une vidéo qui démarre avant y reste parfois figée. Au retour de la petite fenêtre, il se montre sans bouger, pour qu’elle trouve sa place.
    enum Arrivee { case finie, monte, surPlace }
    private(set) var arrivee = Arrivee.finie
    @ObservationIgnored private var arrivees = 0
    /// Comment on tient vraiment l’iPhone ; inconnu tant qu’il est à plat.
    @ObservationIgnored private var tenuCouche: Bool?
    @ObservationIgnored private var fermeture: Task<Void, Never>?
    /// La télécommande de la télé est ouverte.
    var telecommande = false
    /// Le bouton de la vidéo dont le menu est ouvert : les commandes attendent qu’il se referme.
    var menu: String?
    /// Les chaînes entre lesquelles on zappe.
    private(set) var groupe = Groupe.toutes

    init(_ m: Modele) { modele = m }

    private func creerSeance() -> Seance {
        let s = Seance(Seance.Dehors(
            pilote: { [unowned self] m -> any Pilote in if m == .apple { apple } else { vlc } },
            essais: { [unowned self] in essais($0) },
            sonder: { await Reseau().sonder($0.adresse, entetes: $0.entetes) },
            noter: { [unowned self] in modele.prefs.noter($0, $1, $2) },
            montrer: { [unowned self] m, e, echecs in if m.genre == .direct { modele.prefs.hls.retenir(e, apres: echecs) } },
            langues: { [unowned self] in modele.prefs.langues },
            choisies: { [unowned self] in modele.prefs.languesChoisies[$0.cleOeuvre] ?? Langues() },
            retenir: { [unowned self] in modele.prefs.languesChoisies[$0.cleOeuvre] = $1 },
            patience: Self.patience))
        derangements = Derangements(s, self)
        return s
    }
    /// Un iPhone simulé n’a pas de carte graphique : une vidéo met bien plus longtemps à y démarrer.
    private static var patience: Double {
        #if DEBUG
        if ProcessInfo.processInfo.environment["VELVO_PATIENCE"] != nil { return 5 }
        #endif
        return 1
    }
    private func creerTele() -> Tele {
        Tele(Tele.Dehors(
            lien: lien,
            essais: { [unowned self] in essaisTele($0, modele.sources) },
            noter: { [unowned self] in modele.prefs.noter($0, $1, $2) },
            suivant: { [unowned self] in modele.mediaSuivant($0) },
            retrouver: { [unowned self] in await modele.media(cle: $0) },
            langues: { [unowned self] in modele.prefs.langues },
            choisies: { [unowned self] in modele.prefs.languesChoisies[$0.cleOeuvre] ?? Langues() },
            retenir: { [unowned self] in modele.prefs.languesChoisies[$0.cleOeuvre] = $1 }))
    }

    // MARK: Hors de l’appli

    /// Le son continue quand on quitte l’appli ou que l’on éteint l’écran.
    var arrierePlan: Bool { modele.prefs.arrierePlan }
    func cacherImage() { apple.cacher(); vlc.cacher() }
    func montrerImage() { apple.montrer(); vlc.montrer() }
    /// Un ordre vient de l’écran verrouillé : sans image à montrer, le son peut repartir.
    func dehors() { if UIApplication.shared.applicationState == .background, !enPetit { cacherImage() } }

    private func entendre(_ s: Signal) {
        seance.signaler(s)
        // Écran éteint, personne ne verrait l’annonce de l’épisode suivant, et iOS endort vite une appli muette : il part aussitôt.
        if case .fin = s, seance.phase == .fin, arrierePlan, !enPetit, UIApplication.shared.applicationState == .background { passerAuSuivant() }
    }

    // MARK: Lancer

    /// `montrer` : rouvre le lecteur en grand. Sinon, une vidéo rangée en bas y reste.
    func lancer(_ m: Media, montrer: Bool = true) {
        // Un seul écran par abonnement, le plus souvent : ce que l’on choisit part directement sur la télé.
        if tele.connexion != .aucune {
            arreter()
            tele.envoyer(m)
            telecommande = true
            return
        }
        ecranVerrouille.activer()
        brancher()
        if !m.memeLecture(seance.media) || seance.phase == .panne || seance.phase == .repos { seance.ouvrir(m) }
        if montrer || !(reduit || apple.enPetit) { ouvrirPleinEcran() }
        // Choisie dans l’appli : l’image quitte sa petite fenêtre et revient dans le lecteur.
        if montrer, enPetit { apple.fermerPetite(); vlc.fermerPetite() }
    }

    func chaine(_ c: Chaine, dans g: Groupe, montrer: Bool = true) {
        groupe = g
        modele.prefs.groupe = g
        modele.prefs.derniereChaine = c.id
        modele.guide.demander(c)
        lancer(modele.media(c), montrer: montrer)
    }

    /// « Lecture » sur une affiche : le film, ou l’épisode où l’on en est.
    func oeuvre(_ u: Une) async {
        if u.genre == .films { return lancer(modele.media(film: u.oeuvre)) }
        let l = await modele.fiches.charger(.series, u.oeuvre).episodes
        guard let v = modele.prefs.avancements.aVoir(l, serie: u.oeuvre.id), let m = modele.media(serie: u.oeuvre, l, saison: v.episode.saison, numero: v.episode.numero) else { return }
        lancer(m)
    }

    /// Ce que l’on voit, ou ce qui passe sur la télé.
    var media: Media? { tele.connexion == .faite ? tele.media : seance.media }
    var chaineEnCours: Chaine? { media.flatMap(chaine(de:)) }
    func chaine(de m: Media) -> Chaine? { m.genre == .direct ? modele.etalage.chaine(String(m.cle.dropFirst(7))) : nil }

    /// Chaîne suivante (1) ou précédente (-1).
    func zapper(_ pas: Int) {
        guard let c = chaineEnCours else { return }
        var l = modele.chaines(groupe)
        if !l.contains(where: { $0.id == c.id }) { l = modele.chaines(.toutes) }
        if let v = l.voisine(de: c.id, pas), v.id != c.id { chaine(v, dans: groupe, montrer: false) }
    }

    /// Reprend un film, ou un épisode dont il faut parfois demander la liste.
    func reprendre(_ r: Repere) async { if let m = await modele.media(cle: r.cle) { lancer(m) } }

    var suivant: Media? { seance.media.flatMap(modele.mediaSuivant) }
    /// Le compte à rebours peut finir juste quand on arrête tout : il n’y a alors plus rien à enchaîner.
    func passerAuSuivant() { if pleinEcran || reduit || enPetit, let m = suivant { lancer(m, montrer: false) } }

    /// Referme le lecteur ; l’image peut continuer dans sa petite fenêtre.
    func fermer() {
        quitterPleinEcran()
        if !enPetit { arreter() }
    }
    /// Arrête la vidéo, et retire la barre où elle était rangée.
    func arreter() {
        seance.fermer()
        ecranVerrouille.eteindre()
        if reduit { withAnimation(.easeOut(duration: 0.22)) { reduit = false } }
    }
    /// `commeAvant` : au retour de la petite fenêtre, dans le sens où on l’avait laissé.
    private func ouvrirPleinEcran(commeAvant: Bool = false) {
        fermeture?.cancel()
        if !pleinEcran || sEnVa {
            tenuCouche = Self.tenue
            // Rangée en bas, on la regardait debout : la suivante s’ouvre de la même façon.
            if tenuCouche == true { couche = true } else if reduit { couche = false } else if !commeAvant { couche = paysage }
            // Le lecteur est déjà là, rangé en bas ou en train de s’en aller.
            if pleinEcran || reduit { DelegueAppli.tourner(paysage: couche) }
            // Le clavier de la recherche passerait devant l’image.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
        let arrive = !pleinEcran && !reduit
        if arrive {
            arrivee = couche ? .finie : commeAvant ? .surPlace : .monte
            arrivees += 1
        }
        let n = arrivees
        // Couché, l’écran tourne aussitôt : le noir le précède de peu. L’animation n’est finie (`removed`) qu’une fois le lecteur vraiment immobile, un peu après le temps annoncé.
        withAnimation(reduit ? Self.mouvement : couche || arrivee == .surPlace ? .easeOut(duration: 0.15) : .smooth(duration: Self.montee), completionCriteria: .removed) { (sEnVa, pleinEcran, reduit, enBas) = (false, true, false, false) } completion: { [unowned self] in
            // Refermé puis rouvert aussitôt, c’est la seconde arrivée qui compte. Une autre vidéo choisie pendant qu’il monte n’en est pas une.
            if arrive, n == arrivees { arrivee = .finie }
        }
        couvrir(true)
    }
    /// Le temps qu’il met à monter. Le robot des essais le rallonge : l’image arrive alors toujours avant la fin.
    private static let montee: Double = {
        #if DEBUG
        if let s = ProcessInfo.processInfo.environment["VELVO_MONTEE"].flatMap(Double.init) { return s }
        #endif
        return 0.35
    }()

    // MARK: Ranger en bas

    /// Le ressort qui range la vidéo ou la rouvre.
    static let mouvement = Animation.spring(duration: 0.36, bounce: 0.1)
    /// Le doigt déplace la vidéo : le bouton d’où il est parti le suit, et se croirait touché quand il se lève.
    @ObservationIgnored var tiree = false
    func appui(_ faire: () -> Void) { if !tiree { faire() } }

    /// Debout, la vidéo se range au-dessus des onglets.
    func reduire() {
        guard pleinEcran, !couche, !sEnVa else { return }
        couvrir(false)
        withAnimation(Self.mouvement) { (pleinEcran, reduit, enBas) = (false, true, true) }
    }
    func agrandir() { if reduit { ouvrirPleinEcran() } }
    /// La croix de la barre, ou un glissé vers le bas : l’image s’efface avec sa barre, et la vidéo s’arrête ensuite. Sinon, elle s’éteindrait d’abord.
    func retirer() {
        guard reduit else { return }
        let m = seance.media
        withAnimation(.easeOut(duration: 0.22)) { reduit = false }
        Task {
            try? await Task.sleep(for: .milliseconds(240))
            // Une autre a pu être choisie entre-temps.
            if !pleinEcran, !reduit, !enPetit, seance.media == m { arreter() }
        }
    }
    /// Les pages réapparaissent dès que l’image bouge ; elles s’effacent une fois le lecteur bien en place.
    func couvrir(_ oui: Bool) {
        couverture?.cancel()
        if !oui { return couvre = false }
        couverture = Task {
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled, pleinEcran, !sEnVa { couvre = true }
        }
    }

    // MARK: Couché ou debout

    /// Une vidéo s’ouvre couchée. Sans ce réglage, elle s’ouvre comme on tient l’iPhone, donc debout le plus souvent.
    private var paysage: Bool {
        #if DEBUG
        if let p = ProcessInfo.processInfo.environment["VELVO_PAYSAGE"] { return p == "1" }
        #endif
        return modele.prefs.enPaysage
    }
    /// Le bouton du lecteur, pour cette vidéo seulement.
    func tourner() { coucher(!couche) }
    private func coucher(_ oui: Bool) {
        guard pleinEcran, !sEnVa, couche != oui else { return }
        couche = oui
        DelegueAppli.tourner(paysage: oui)
    }
    /// L’iPhone a bougé : s’il a vraiment changé de sens, l’image suit. Le verrouillage de la rotation d’iOS l’en empêche.
    func pivoter() {
        guard let t = Self.tenue, t != tenuCouche else { return }
        // Posé à plat puis repris debout : on le tient comme au lancement d’une vidéo, il n’a pas tourné.
        let vrai = tenuCouche != nil || t
        tenuCouche = t
        if vrai { coucher(t) }
    }
    private static var tenue: Bool? {
        switch UIDevice.current.orientation {
        case .landscapeLeft, .landscapeRight: true
        case .portrait: false
        default: nil
        }
    }
    /// L’écran se redresse, puis le lecteur se referme. En même temps, iOS hésiterait entre couché et debout, et les pages du dessous garderaient des marges d’écran couché.
    @discardableResult private func quitterPleinEcran(apres attente: Double = 0) -> Task<Void, Never>? {
        guard pleinEcran, !sEnVa else { return fermeture }
        couvrir(false)
        // Debout, il n’y a rien à redresser : il se referme aussitôt.
        if attente == 0, DelegueAppli.debout {
            withAnimation(.smooth(duration: 0.32)) { pleinEcran = false }
            return nil
        }
        sEnVa = true
        fermeture = Task {
            if attente > 0 { try? await Task.sleep(for: .seconds(attente)) }
            if Task.isCancelled { return }
            await DelegueAppli.redresser()
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { pleinEcran = false } }
        }
        return fermeture
    }

    /// La petite fenêtre : on y revient d’un geste, et la fermer arrête la vidéo.
    private func brancher() {
        let rouvrir = { [unowned self] in if seance.media != nil { ouvrirPleinEcran(commeAvant: true) } }
        let ferme = { [unowned self] in if !(pleinEcran || reduit) || sEnVa { arreter() } }
        (apple.rouvrir, apple.ferme, vlc.rouvrir, vlc.ferme, apple.vlc) = (rouvrir, ferme, rouvrir, ferme, vlc)
    }
    var enPetit: Bool { apple.enPetit || vlc.enPetit }
    func rapetisser() {
        rapetisse = true
        if seance.essai?.moteur == .vlc { vlc.rapetisser() } else { apple.rapetisser() }
        // Le lecteur se referme une fois la petite fenêtre ouverte.
        Task {
            defer { rapetisse = false }
            for _ in 0..<30 {
                try? await Task.sleep(for: .milliseconds(100))
                if enPetit {
                    quitterPleinEcran()
                    return
                }
            }
        }
    }

    // MARK: Format de l’image

    /// Ce à quoi il tient : la chaîne, même pour une émission à revoir ; le film ; ou toute la série.
    private var cleFormat: String? {
        guard let m = seance.media else { return nil }
        guard m.genre == .rejeu, let fin = m.cle.lastIndex(of: "@") else { return m.cleOeuvre }
        return "direct:" + m.cle[..<fin].dropFirst("rejeu:".count)
    }
    var format: Format {
        get { cleFormat.flatMap { modele.prefs.formats[$0] } ?? .entiere }
        set { if let c = cleFormat { modele.prefs.formats[c] = newValue == .entiere ? nil : newValue } }
    }
    /// Celui d’avant, sur cette même vidéo.
    @ObservationIgnored private var avantDeRemplir: (cle: String, format: Format)?
    /// Les deux flèches ou deux doigts : l’écran rempli, puis l’image comme elle était. Une chaîne remise d’aplomb le reste.
    func remplir(_ oui: Bool) {
        guard let c = cleFormat, oui != (format == .remplir) else { return }
        if oui { avantDeRemplir = (c, format) }
        format = oui ? .remplir : avantDeRemplir.flatMap { $0.cle == c ? $0.format : nil } ?? .entiere
    }

    // MARK: Langues

    /// Pour toutes les vidéos, celle-ci comprise : ce que l’on y avait choisi à la main s’efface.
    func vouloir(audio: String?) {
        modele.prefs.langues.audio = audio
        oublier { ($0.audio, $0.nomAudio) = (nil, nil) }
    }
    func vouloir(textes: Langues.Textes) {
        modele.prefs.langues.textes = textes
        oublier { ($0.textes, $0.nomTextes) = (nil, nil) }
    }
    private func oublier(_ faire: (inout Langues) -> Void) {
        if let c = seance.media?.cleOeuvre, var l = modele.prefs.languesChoisies[c] {
            faire(&l)
            modele.prefs.languesChoisies[c] = l == Langues() ? nil : l
        }
        seance.revoirLangues()
    }

    // MARK: Télé

    /// Envoie sur cette télé ce que l’on regarde, ou ce titre.
    func versTele(_ a: Appareil, _ voulu: Media? = nil) {
        var m = voulu ?? seance.media
        // Celle que l’on regarde continue là-bas où elle en est. Une autre peut avoir été choisie pendant qu’elle est rangée en bas.
        if let ici = seance.media, ici.genre != .direct, m?.memeLecture(ici) == true { m?.depart = seance.phase == .fin ? 0 : seance.position }
        arreter()
        // La feuille où l’on a choisi la télé se referme d’abord, puis le lecteur ; la télécommande s’ouvre ensuite.
        let couvert = pleinEcran, depart = quitterPleinEcran(apres: 0.5)
        tele.connecter(a, m)
        Task {
            await depart?.value
            if couvert { try? await Task.sleep(for: .seconds(0.7)) }
            telecommande = tele.connexion != .aucune
        }
    }

    /// Rend l’image à l’iPhone, au même endroit.
    func quitterTele(continuer: Bool) {
        let m = tele.quitter()
        telecommande = false
        guard continuer, let m else { return }
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            lancer(m)
        }
    }

    // MARK: Adresses

    private func essais(_ m: Media) -> [Essai] {
        if let t = telechargements(m) { return t }
        // Un programme à revoir : le même existe en un seul fichier, que VLC sait lire.
        if let a = m.adresse {
            let v = m.versions.first
            return modele.prefs.hls.ranger([Essai(adresse: a, moteur: .apple, hls: true, entetes: v?.entetes ?? [:], version: v), Essai(adresse: String(a.dropLast(4)) + "ts", moteur: .vlc, hls: false, entetes: v?.entetes ?? [:], version: v)])
        }
        let l = VelvoCoeur.essais(m.genre, m.versions, modele.sources, choisie: m.choisie)
        return m.genre == .direct ? modele.prefs.hls.ranger(l) : l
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
