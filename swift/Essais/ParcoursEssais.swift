import XCTest

/// Parcourt l’appli comme le ferait quelqu’un, avec le faux fournisseur, et photographie chaque écran.
@MainActor final class ParcoursEssais: XCTestCase {
    private var a: XCUIApplication!
    private var serveur: String { ProcessInfo.processInfo.environment["VELVO_SERVEUR"] ?? "http://127.0.0.1:8123" }

    override func setUp() async throws { continueAfterFailure = true }

    // MARK: Outils

    /// `verrou` : iOS a préparé l’appli avant le premier déverrouillage de l’iPhone. `couche` : les vidéos s’ouvrent couchées, ou comme on tient l’iPhone ; absent, comme le veulent les réglages. `lente` : le lecteur met quatre secondes à monter, et l’image arrive avant la fin.
    private func ouvrir(remise: Bool = false, verrou: Bool = false, couche: Bool? = true, patience: Int = 600, lente: Bool = false, traduction: String? = nil) {
        a = XCUIApplication()
        a.launchArguments = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        // Le robot est lent : les commandes du lecteur l’attendent.
        a.launchEnvironment["VELVO_PATIENCE"] = "\(patience)"
        if let couche { a.launchEnvironment["VELVO_PAYSAGE"] = couche ? "1" : "0" }
        if lente { a.launchEnvironment["VELVO_MONTEE"] = "4" }
        if let traduction { a.launchEnvironment["VELVO_TRADUCTION"] = traduction }
        a.launchEnvironment["VELVO_ARRIVE"] = Self.arrivee
        if let d = ProcessInfo.processInfo.environment["VELVO_PHOTOS"] { a.launchEnvironment["VELVO_JOURNAL"] = d + "/lecteur.log" }
        // Il écrit sinon plusieurs lignes de journal pour chaque élément qu’il regarde : trente secondes par question sur une longue liste.
        a.launchEnvironment["OS_ACTIVITY_MODE"] = "disable"
        if remise { a.launchEnvironment["VELVO_REMISE"] = "1" }
        if verrou { a.launchEnvironment["VELVO_VERROU"] = "1" }
        a.launch()
    }
    /// Garde aussi une photo de l’iPhone pendant que l’on est ailleurs. Simulé, il n’ouvre jamais la petite fenêtre : quitter l’appli revient à éteindre l’écran.
    private func quitterEtRevenir(_ nom: String, pendant s: Double = 5) {
        XCUIDevice.shared.press(.home)
        let limite = Date().addingTimeInterval(15)
        while a.state == .runningForeground, Date() < limite { attendre(0.3) }
        photo(nom, apres: s)
        a.activate()
        attendre(2)
    }
    private static let arrivee = "/tmp/velvo-arrive"
    /// Ce qu’un iPhone simulé ne vit jamais : « appel », « raccroche », « debranche ».
    private func arrive(_ quoi: String) { try? quoi.write(toFile: Self.arrivee, atomically: true, encoding: .utf8) }
    nonisolated private static func ranger(_ d: Data, _ nom: String) {
        guard let dossier = ProcessInfo.processInfo.environment["VELVO_PHOTOS"] else { return }
        try? d.write(to: URL(fileURLWithPath: dossier).appendingPathComponent(nom + ".png"))
    }
    private func photo(_ nom: String, apres s: Double = 1.2) {
        attendre(s)
        Self.ranger(XCUIScreen.main.screenshot().pngRepresentation, nom)
    }
    private func attendre(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
    /// Ce que l’on voit au milieu de cet élément est-il rouge ?
    private func rouge(_ e: XCUIElement) -> Bool {
        let f = e.frame
        guard let g = XCUIScreen.main.screenshot().image.cgImage else { return false }
        let k = CGFloat(g.width) / a.frame.width
        guard let un = g.cropping(to: CGRect(x: f.midX * k, y: f.midY * k, width: 1, height: 1)) else { return false }
        var p = [UInt8](repeating: 0, count: 4)
        p.withUnsafeMutableBytes { m in
            let c = CGContext(data: m.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.draw(un, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return p[0] > 170 && p[1] < 110 && p[2] < 110
    }
    private func bouton(_ texte: String) -> XCUIElement { a.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", texte)).firstMatch }
    @discardableResult private func toucher(_ e: XCUIElement, _ quoi: String, _ delai: Double = 8, ligne: UInt = #line) -> Bool {
        guard present(e, quoi, delai, ligne: ligne) else { return false }
        if e.isHittable { e.tap() } else { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        return true
    }
    /// Attend un élément ; s’il n’arrive pas, garde l’écran et tout ce qu’il contient.
    @discardableResult private func present(_ e: XCUIElement, _ quoi: String, _ delai: Double = 8, ligne: UInt = #line) -> Bool {
        if e.waitForExistence(timeout: delai) { return true }
        XCTFail("introuvable : \(quoi)", line: ligne)
        Self.ranger(XCUIScreen.main.screenshot().pngRepresentation, "echec-\(ligne)")
        Self.ranger(Data(a.debugDescription.utf8), "echec-\(ligne)-arbre")
        return false
    }
    /// Le premier bouton dont le nom commence ainsi.
    private func commence(_ texte: String) -> XCUIElement { a.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", texte)).firstMatch }
    private func onglet(_ nom: String) {
        // Sous iOS 26, la recherche replie les onglets en un seul bouton, celui d’où l’on vient.
        let replies = a.tabBars.buttons.matching(NSPredicate(format: "value == %@", "Condensé")).firstMatch
        if !a.tabBars.buttons[nom].firstMatch.exists, replies.exists {
            toucher(replies, "onglets repliés")
            attendre(1)
        }
        toucher(a.tabBars.buttons[nom].firstMatch, "onglet \(nom)", 20)
    }
    private func point(_ x: Double, _ y: Double) -> XCUICoordinate { a.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
    private var video: XCUIElement { a.descendants(matching: .any)["video"].firstMatch }
    private func retour(ligne: UInt = #line) {
        toucher(a.navigationBars.buttons["BackButton"].firstMatch, "retour", 6, ligne: ligne)
        attendre(1)
    }
    private func commandes(ligne: UInt = #line) {
        if a.buttons["Fermer"].firstMatch.exists { return }
        toucher(video, "vidéo", ligne: ligne)
        attendre(0.6)
    }
    /// Cache les commandes, pour ne voir que l’image.
    private func sansCommandes() {
        guard a.buttons["Fermer"].firstMatch.exists else { return }
        toucher(video, "vidéo")
        attendre(0.6)
    }
    private func fermerLecteur(ligne: UInt = #line) {
        commandes(ligne: ligne)
        toucher(a.buttons["Fermer"].firstMatch, "fermer le lecteur", ligne: ligne)
        // L’écran se redresse d’abord, et la machine y met parfois plusieurs secondes.
        attendre(2.5)
        let limite = Date().addingTimeInterval(40)
        while video.exists, Date() < limite { attendre(1) }
        XCTAssertFalse(video.exists, "le lecteur reste ouvert", line: ligne)
    }
    /// Après un saut, la frise avance avec le film.
    private func suivi(ligne: UInt = #line) {
        let avant = minutage()
        attendre(3)
        XCTAssertGreaterThan(minutage(), avant, "la frise ne suit plus l’image", line: ligne)
    }
    /// La feuille « Sur la télé » dit quand c’est VLC qui lit.
    private func parVlc(_ delai: Double = 1.5, ligne: UInt = #line) -> Bool {
        commandes(ligne: ligne)
        guard toucher(a.buttons["Sur la télé"].firstMatch, "sur la télé", ligne: ligne) else { return false }
        let oui = a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "AirPlay ne sait pas")).firstMatch.waitForExistence(timeout: delai)
        toucher(a.navigationBars.buttons["Fermer"].firstMatch, "fermer la feuille", ligne: ligne)
        attendre(0.8)
        return oui
    }
    /// Fait défiler sans élan jusqu’à ce que l’élément soit bien en vue, loin de la barre du bas.
    private func descendre(vers e: XCUIElement) {
        var vu = false
        for _ in 0..<10 {
            let y = e.exists ? e.frame.midY : nil
            if let y, y > 130, y < a.frame.height * 0.72 { return }
            // Un geste un peu vif l’a parfois dépassé.
            let revenir = y.map { $0 <= 130 } ?? vu
            vu = vu || y != nil
            point(0.5, revenir ? 0.42 : 0.72).press(forDuration: 0.02, thenDragTo: point(0.5, revenir ? 0.62 : 0.38), withVelocity: 700, thenHoldForDuration: 0.15)
            attendre(0.6)
        }
    }
    /// L’accueil se prépare derrière le rideau : on attend que celui-ci soit parti, avec son panneau.
    private func accueilPret(ligne: UInt = #line) {
        let panneau = a.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Catalogue")).firstMatch
        let d = a.tabBars.buttons["Direct"].firstMatch, erreur = a.staticTexts["erreur"].firstMatch, limite = Date().addingTimeInterval(150)
        while panneau.exists || !(d.exists && d.isHittable) {
            if Date() > limite {
                Self.ranger(XCUIScreen.main.screenshot().pngRepresentation, "echec-accueil")
                return XCTFail("l’accueil n’arrive pas", line: ligne)
            }
            // Une machine à bout de souffle dépasse le temps laissé au serveur : on recommence, comme à la main.
            if erreur.exists {
                photo("reprise-connexion", apres: 0.2)
                a.buttons["Se connecter"].firstMatch.tap()
                attendre(3)
            }
            attendre(0.5)
        }
    }

    // MARK: Connexion

    func test1MauvaisCodes() {
        ouvrir(remise: true)
        photo("01-connexion", apres: 3)
        toucher(a.buttons["Saisir mes codes moi-même"], "saisie")
        remplir("faux")
        photo("02-codes", apres: 0.6)
        toucher(a.buttons["Se connecter"], "se connecter")
        XCTAssertTrue(a.staticTexts["erreur"].waitForExistence(timeout: 60), "aucune erreur affichée")
        photo("03-codes-refuses", apres: 0.8)
    }

    private func remplir(_ motDePasse: String) {
        let s = a.textFields["http://exemple.tv:8080"].firstMatch
        if toucher(s, "serveur") { s.typeText(serveur) }
        let u = a.textFields["Obligatoire"].firstMatch
        if toucher(u, "identifiant") { u.typeText("demo") }
        let p = a.secureTextFields["Obligatoire"].firstMatch
        if toucher(p, "mot de passe") { p.typeText(motDePasse) }
    }

    func test2Connexion() {
        ouvrir(remise: true)
        UIPasteboard.general.string = "Bonjour,\nServeur : \(serveur)\nIdentifiant : demo\nMot de passe : secret\nBonne soirée"
        let coller = a.descendants(matching: .any)["coller"].firstMatch
        toucher(coller, "coller", 12)
        photo("04-codes-reconnus", apres: 0.8)
        // Chaque ligne du panneau se lit d’un bloc : « Catalogue, Les films arrivent ».
        let ligne = a.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Catalogue")).firstMatch
        if !ligne.waitForExistence(timeout: 6), !a.tabBars.buttons["Direct"].firstMatch.exists {
            // Le presse-papiers n’est pas arrivé : on saisit les codes.
            XCTFail("coller n’a rien donné")
            toucher(a.buttons["Saisir mes codes moi-même"], "saisie")
            remplir("secret")
            toucher(a.buttons["Se connecter"], "se connecter")
        }
        accueilPret()
        photo("05-accueil", apres: 6)
    }

    /// Un simple lien M3U, collé lui aussi.
    func test0M3u() {
        ouvrir(remise: true)
        UIPasteboard.general.string = "\(serveur)/liste.m3u"
        toucher(a.descendants(matching: .any)["coller"].firstMatch, "coller", 12)
        accueilPret()
        photo("60-m3u-accueil", apres: 6)
        onglet("Direct")
        photo("61-m3u-direct", apres: 2.5)
        toucher(bouton("Generales"), "catégorie")
        // Le guide d’une liste M3U arrive d’un bloc, après les chaînes.
        present(a.buttons.matching(NSPredicate(format: "label MATCHES %@", "1, U.*4K, .+")).firstMatch, "programme de la première chaîne", 60)
        photo("62-m3u-chaines", apres: 2.5)
        onglet("Films")
        photo("63-m3u-films", apres: 2.5)
    }

    // MARK: VLC

    /// Un fournisseur sans HLS : le direct passe par VLC.
    func testVlcDirect() {
        ouvrir(remise: true)
        UIPasteboard.general.string = "Serveur : \(serveur)\nIdentifiant : sanshls\nMot de passe : secret"
        toucher(a.descendants(matching: .any)["coller"].firstMatch, "coller", 12)
        accueilPret()
        attendre(4)
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie", 20)
        attendre(2)
        toucher(bouton("Une"), "chaîne")
        photo("70-vlc-direct", apres: 9)
        commandes()
        photo("71-vlc-direct-commandes", apres: 0.8)
        XCTAssertTrue(parVlc(5), "la chaîne n’est pas lue par VLC")
        // Au-delà de la première boucle d’images.
        photo("72-vlc-direct-plus-tard", apres: 25)
        // D’une chaîne à l’autre, puis dehors : VLC s’arrête deux fois, et l’appli répond toujours.
        toucher(a.buttons["Chaîne suivante"].firstMatch, "chaîne suivante")
        photo("79-vlc-chaine-suivante", apres: 9)
        quitterEtRevenir("83-vlc-quittee")
        commandes()
        XCTAssertTrue(a.buttons["Pause"].firstMatch.waitForExistence(timeout: 12), "la chaîne ne joue plus au retour")
        photo("84-vlc-retour", apres: 1)
        fermerLecteur()
        XCTAssertTrue(a.navigationBars.buttons["BackButton"].firstMatch.waitForExistence(timeout: 5), "la liste des chaînes ne revient pas")
    }

    /// Un fournisseur qui met sept secondes à ouvrir une chaîne : sous iOS 26, le lecteur d’Apple reste alors bloqué si l’on ne rouvre pas.
    func testServeurLent() {
        ouvrir(remise: true)
        UIPasteboard.general.string = "Serveur : \(serveur)\nIdentifiant : lent\nMot de passe : secret"
        toucher(a.descendants(matching: .any)["coller"].firstMatch, "coller", 12)
        accueilPret()
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie", 20)
        attendre(2)
        toucher(bouton("Une"), "chaîne")
        depart("la chaîne lente", 45)
        photo("85-serveur-lent", apres: 1)
        XCTAssertFalse(parVlc(), "VLC a pris le relais")
        fermerLecteur()
    }
    /// Attend la première image et dit au bout de combien de temps elle est venue. Les machines d’essai se figent parfois plus de vingt secondes, serveur compris : l’appli n’a pas à en répondre.
    private func depart(_ quoi: String, _ delai: Double = 90, debout: Bool = false, ligne: UInt = #line) {
        let debut = Date()
        // Avant que le lecteur ait pris son sens, c’est encore la page que l’on voit. Une image compte si elle est toujours là une seconde après.
        let lance = { self.couchee != debout && self.image }
        // Une photo toutes les deux secondes : davantage chargerait encore la machine.
        while Date().timeIntervalSince(debut) < delai {
            if lance() { attendre(1); if lance() { break } }
            attendre(2)
        }
        XCTAssertTrue(image, "\(quoi) ne part pas", line: ligne)
        print("MESURE \(quoi) : image au bout de \(Int(Date().timeIntervalSince(debut))) s")
        // Deux fois : la première, c’est peut-être le lecteur qui finit de monter.
        XCTAssertTrue(bouge(libre) && bouge(libre), "\(quoi) : l’image est figée", line: ligne)
    }
    /// Un morceau de l’image où aucune commande ne se pose : le rond qui tourne ferait croire qu’elle bouge. Couché, la photo reste rangée debout.
    private var libre: CGRect { couchee ? CGRect(x: 0.3, y: 0.2, width: 0.4, height: 0.15) : CGRect(x: 0.2, y: 0.235, width: 0.6, height: 0.05) }
    private var couchee: Bool { a.frame.width > a.frame.height }
    /// L’écran montre-t-il autre chose que du noir, de part et d’autre des commandes ?
    private var image: Bool { eclaire(couchee ? [(0.38, 0.3), (0.62, 0.3), (0.38, 0.7), (0.62, 0.7)] : [(0.3, 0.1), (0.7, 0.1), (0.3, 0.25), (0.7, 0.25)]) }
    /// L’un de ces points de la photo est-il autre chose que du noir ? Couché, elle reste rangée debout.
    private func eclaire(_ points: [(Double, Double)]) -> Bool {
        guard let g = XCUIScreen.main.screenshot().image.cgImage else { return false }
        return points.contains { x, y in
            guard let un = g.cropping(to: CGRect(x: Double(g.width) * x, y: Double(g.height) * y, width: 1, height: 1)) else { return false }
            var p = [UInt8](repeating: 0, count: 4)
            p.withUnsafeMutableBytes { m in
                let c = CGContext(data: m.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                c?.draw(un, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            return Int(p[0]) + Int(p[1]) + Int(p[2]) > 90
        }
    }

    /// Une chaîne en H.265 : l’iPhone n’en joue que le son. VLC prend le relais, et la fois d’après il passe le premier.
    func testVlcSecours() {
        ouvrir(remise: true)
        UIPasteboard.general.string = "Serveur : \(serveur)\nIdentifiant : demo\nMot de passe : secret"
        toucher(a.descendants(matching: .any)["coller"].firstMatch, "coller", 12)
        accueilPret()
        onglet("Recherche")
        let champ = a.searchFields.firstMatch
        guard toucher(champ, "champ de recherche", 20) else { return }
        champ.typeText("vertige\n")
        guard toucher(bouton("Vertige"), "la chaîne Vertige") else { return }
        photo("80-h265-relais", apres: 12)
        XCTAssertTrue(parVlc(20), "VLC n’a pas pris le relais")
        photo("81-h265-vlc", apres: 8)
        fermerLecteur()
        guard toucher(bouton("Vertige"), "la chaîne Vertige, de nouveau") else { return }
        attendre(1)
        XCTAssertTrue(parVlc(), "la seconde fois, VLC aurait dû passer le premier")
        photo("82-h265-seconde-fois", apres: 4)
        fermerLecteur()
    }

    /// Un vrai MKV, avec deux langues et deux sous-titres.
    func testVlcFilm() {
        ouvrir()
        onglet("Recherche")
        let champ = a.searchFields.firstMatch
        guard toucher(champ, "champ de recherche", 20) else { return }
        champ.typeText("dernier mer\n")
        guard toucher(bouton("Le Dernier Méridien"), "Le Dernier Méridien") else { return }
        attendre(2)
        // À la seconde chance, il est peut-être déjà commencé.
        let deja = a.buttons["Reprendre"].firstMatch
        toucher(deja.exists ? deja : a.buttons["Lecture"].firstMatch, "lecture")
        depart("le film avec VLC")
        photo("73-vlc-film", apres: 2)
        commandes()
        let avant = minutage()
        choisir("Langue", "Anglais", garder: "74-vlc-langue")
        dit("Langue", "Anglais")
        choisir("Sous-titres", "Anglais", garder: "74-vlc-sous-titres")
        dit("Sous-titres", "Anglais")
        photo("75-vlc-sous-titres-choisis", apres: 1)
        sansCommandes()
        // Entre deux phrases, l’image est nue : une seule photo ne prouverait rien.
        photo("76-vlc-sous-titres-1", apres: 2.5)
        photo("76-vlc-sous-titres-2", apres: 1)
        commandes()
        XCTAssertGreaterThan(minutage(), avant, "le film n’avance pas")
        toucher(a.buttons["Avancer de 10 secondes"].firstMatch, "avancer")
        toucher(a.buttons["Avancer de 10 secondes"].firstMatch, "avancer")
        // Les commandes sont là : les sous-titres passent au-dessus de la frise.
        photo("77-vlc-saut-1", apres: 3)
        photo("77-vlc-saut-2", apres: 1)
        XCTAssertGreaterThan(minutage(), avant + 18, "le saut n’a rien fait")
        suivi()
        toucher(a.buttons["Pause"].firstMatch, "pause")
        attendre(1)
        let fige = minutage()
        attendre(2.5)
        XCTAssertEqual(minutage(), fige, accuracy: 1, "la pause n’arrête rien")
        toucher(a.buttons["Lecture"].firstMatch, "reprendre")
        attendre(1)
        // Le film s’arrête pendant un appel et repart ensuite ; quand les écouteurs se débranchent, il attend qu’on le relance.
        let joue = a.buttons["Pause"].firstMatch
        XCTAssertTrue(joue.waitForExistence(timeout: 8), "le film ne repart pas")
        arrive("appel")
        XCTAssertTrue(joue.waitForNonExistence(timeout: 12), "l’appel n’arrête pas le film")
        arrive("raccroche")
        XCTAssertTrue(joue.waitForExistence(timeout: 12), "le film ne repart pas après l’appel")
        arrive("debranche")
        XCTAssertTrue(joue.waitForNonExistence(timeout: 12), "le film continue sans les écouteurs")
        toucher(a.buttons["Lecture"].firstMatch, "reprendre")
        XCTAssertTrue(joue.waitForExistence(timeout: 8), "le film ne repart pas")
        // L’écran que l’on éteint : une pause, et l’on retrouve sa place.
        let place = minutage()
        quitterEtRevenir("77-vlc-ecran-eteint")
        XCTAssertTrue(joue.waitForNonExistence(timeout: 12), "le film continue en arrière-plan")
        XCTAssertEqual(minutage(), place, accuracy: 20, "le film a perdu sa place")
        photo("77-vlc-retour-en-pause")
        toucher(a.buttons["Lecture"].firstMatch, "reprendre")
        photo("77-vlc-retour-repart", apres: 3)
        a.descendants(matching: .any)["frise"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        attendre(3)
        XCTAssertEqual(minutage(), 100, accuracy: 20, "la frise ne mène pas au milieu")
        suivi()
        fermerLecteur()
        photo("78-vlc-reprendre", apres: 1)
    }
    /// La position affichée, en secondes.
    private func minutage(ligne: UInt = #line) -> Int {
        let f = a.descendants(matching: .any)["frise"].firstMatch
        guard present(f, "la frise", ligne: ligne) else { return 0 }
        let t = f.value as? String ?? ""
        return t.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) }
    }

    /// Secondes de vidéo par seconde de montre.
    private func allure() -> Double {
        let (debut, avant) = (Date(), minutage())
        attendre(8)
        return Double(minutage() - avant) / Date().timeIntervalSince(debut)
    }
    private func toucherFrise(_ part: Double) { a.descendants(matching: .any)["frise"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: part, dy: 0.5)).tap() }

    // MARK: Accueil

    func test3Accueil() {
        ouvrir()
        accueilPret()
        photo("06-accueil", apres: 5)
        a.swipeLeft()
        point(0.8, 0.45).press(forDuration: 0.05, thenDragTo: point(0.15, 0.45))
        photo("07-accueil-suivant", apres: 2)
        for i in 1...3 {
            a.swipeUp()
            photo("08-accueil-bas-\(i)", apres: 1.8)
        }
        XCUIDevice.shared.press(.home)
        _ = XCUIApplication(bundleIdentifier: "com.apple.springboard").icons["Velvo"].waitForExistence(timeout: 10)
        photo("09-icone", apres: 4)
    }

    // MARK: Direct

    func test4Direct() {
        ouvrir()
        onglet("Direct")
        photo("10-direct", apres: 3)
        toucher(a.buttons["EU"].firstMatch, "pastille EU")
        photo("11-direct-europe", apres: 1.5)
        toucher(bouton("Belgium"), "Belgique")
        photo("12-direct-pays-deplie", apres: 1.5)
        toucher(a.buttons["AR"].firstMatch, "pastille AR")
        photo("13-direct-ar", apres: 1.5)
        toucher(a.buttons["France"].firstMatch, "pastille France")
        attendre(1)
        let champ = a.textFields.firstMatch
        if toucher(champ, "recherche de catégorie") {
            champ.typeText("spo")
            photo("14-direct-recherche", apres: 1.5)
            toucher(a.buttons["Effacer"].firstMatch, "effacer")
            champ.typeText("\n")
        }
        toucher(bouton("Generales"), "catégorie")
        photo("15-chaines", apres: 3)
        // Le pouce sur le bord.
        let regle = a.descendants(matching: .any)["regle"].firstMatch
        if regle.waitForExistence(timeout: 5) {
            let rafale = Rafale()
            regle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).press(forDuration: 0.3, thenDragTo: regle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)), withVelocity: 160, thenHoldForDuration: 4)
            for (i, p) in rafale.finir().enumerated() { Self.ranger(p, "16-chaines-pouce-\(i + 1)") }
        } else { XCTFail("règle introuvable") }
        photo("17-chaines-apres-saut", apres: 2)
    }

    func test5Lecteur() {
        ouvrir()
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie", 20)
        attendre(2)
        let revenir = a.navigationBars.buttons["BackButton"].firstMatch, place = revenir.frame
        toucher(bouton("Une"), "chaîne")
        photo("20-lecteur", apres: 5)
        sansCommandes()
        photo("21-lecteur-seul", apres: 0.6)
        commandes()
        photo("22-lecteur-commandes", apres: 0.4)
        // Les commandes vont et viennent : en apparaissant, elles ont déjà arrêté l’appli, mais pas à chaque fois.
        for _ in 1...8 {
            sansCommandes()
            commandes()
        }
        if toucher(a.buttons["Chaînes"].firstMatch, "liste des chaînes") {
            photo("23-lecteur-chaines", apres: 2)
            point(0.85, 0.5).tap()
            attendre(0.8)
        }
        commandes()
        // L’un rend parfois ce que l’autre rate : on passe de l’un à l’autre à la main.
        for (nom, vlc) in [("VLC", true), ("iPhone", false)] {
            choisir("Image", nom, garder: vlc ? "24-lecteur-image" : "24-lecteur-image-vlc")
            attendre(vlc ? 5 : 2)
            XCTAssertEqual(parVlc(vlc ? 8 : 1.5), vlc, "le lecteur choisi n’a pas pris la suite")
            commandes()
            XCTAssertTrue(a.buttons["Pause"].firstMatch.waitForExistence(timeout: 10), "la chaîne ne joue plus avec le lecteur choisi")
        }
        commandes()
        if toucher(a.buttons["Sur la télé"].firstMatch, "sur la télé") {
            photo("25-sur-la-tele", apres: 1.5)
            toucher(a.navigationBars.buttons["Fermer"].firstMatch, "fermer la feuille")
            attendre(0.8)
        }
        XCTAssertFalse(parVlc(), "la chaîne n’est plus lue par le lecteur d’Apple")
        // L’écran éteint puis rallumé : la chaîne reprend d’elle-même.
        quitterEtRevenir("26-ecran-eteint")
        commandes()
        XCTAssertTrue(a.buttons["Pause"].firstMatch.waitForExistence(timeout: 12), "la chaîne ne reprend pas au retour")
        toucher(a.buttons["Chaîne suivante"].firstMatch, "chaîne suivante")
        photo("26-lecteur-chaine-suivante", apres: 4)
        fermerLecteur()
        photo("27-retour-debout", apres: 1)
        XCTAssertLessThan(a.frame.width, a.frame.height, "l’appli reste couchée après le lecteur")
        XCTAssertEqual(revenir.frame.minX, place.minX, accuracy: 1, "la barre du haut a changé de place")
        XCTAssertEqual(revenir.frame.minY, place.minY, accuracy: 1, "la barre du haut a changé de hauteur")
        // Le titre de la catégorie, entre la barre et la première chaîne.
        let titre = a.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Generales, 48")).firstMatch, premiere = bouton("1, Une")
        if present(titre, "titre de la catégorie", 3), present(premiere, "première chaîne", 3) {
            XCTAssertLessThan(titre.frame.midY, premiere.frame.minY, "le titre de la catégorie est sorti de sa place")
            XCTAssertGreaterThan(titre.frame.midY, revenir.frame.maxY, "le titre de la catégorie est sous la barre")
        }
        retour()
        photo("28-annuaire-au-retour", apres: 1)
        XCTAssertTrue(a.buttons["EU"].firstMatch.isHittable, "les pays ne sont plus là au retour")
    }

    // MARK: Films et séries

    func test6Films() {
        ouvrir()
        onglet("Films")
        photo("30-films", apres: 8)
        toucher(bouton("En 4K"), "catégorie de films")
        photo("31-films-liste", apres: 3)
        if toucher(bouton("Rue des Lampions"), "un film", 5) {
            photo("32-film-simple", apres: 3)
            retour()
        }
        onglet("Séries")
        photo("38-series", apres: 2.5)
        toucher(a.tables.firstMatch.cells.element(boundBy: 1).buttons.firstMatch, "catégorie de séries")
        photo("39-series-liste", apres: 2.5)
        onglet("Recherche")
        let champ = a.searchFields.firstMatch
        if toucher(champ, "champ de recherche") {
            photo("33-recherche-vide", apres: 1)
            // Ce qui se lit à côté d’un nom se tape aussi.
            champ.typeText("hexa 4k")
            present(bouton("HEXA, 4K"), "une chaîne trouvée par sa qualité")
            photo("33-recherche-4k", apres: 1)
            // Le fournisseur en a, mais aucun chemin n’y mène.
            for (mot, avant) in [("nuit rose", 7), ("film pour adultes", 9)] {
                champ.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: avant) + mot)
                present(a.staticTexts["Rien pour « \(mot) »"].firstMatch, "rien pour les adultes")
            }
            photo("33-recherche-adultes", apres: 0.6)
            champ.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 17))
            champ.typeText("mar")
            photo("34-recherche", apres: 2.5)
            champ.typeText("\n")
            attendre(1)
            // La série, pas le programme du même nom.
            if toucher(bouton("Les Marées, 2026"), "Les Marées") {
                photo("35-serie", apres: 4)
                a.swipeUp()
                photo("36-serie-episodes", apres: 2)
                a.swipeUp()
                photo("37-serie-bas", apres: 2)
            }
        }
    }

    /// La croix, à droite du champ, ferme la recherche et ramène là où l’on était.
    private func quitterRecherche(vers nom: String, ligne: UInt = #line) {
        let champ = a.searchFields.firstMatch
        guard present(champ, "le champ de recherche", ligne: ligne) else { return }
        champ.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: 36, dy: 0)).tap()
        present(a.tabBars.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", nom)).firstMatch, "le retour à \(nom)", ligne: ligne)
        XCTAssertTrue(champ.waitForNonExistence(timeout: 4), "la recherche reste ouverte", line: ligne)
    }

    /// Des gestes sans hâte : chaque rangée passe lentement au bord de l’écran. Une pile paresseuse aux rangées inégales y a déjà figé iOS 26.
    private func parcourir(_ fois: Int) { for _ in 0..<fois { glisser(0.6, 0.45) } }

    /// Les longues pages se parcourent jusqu’en bas sans se figer.
    func testDefiler() {
        ouvrir()
        accueilPret()
        let soir = a.buttons["Ce soir"].firstMatch
        descendre(vers: soir)
        if toucher(soir, "ce soir") {
            attendre(4)
            parcourir(7)
            photo("180-ce-soir-bas")
            retour()
        }
        parcourir(8)
        photo("181-accueil-bas")
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie", 20)
        attendre(2)
        bouton("Une").press(forDuration: 2)
        guard toucher(a.buttons["Programme"].firstMatch, "programme") else { return }
        attendre(3)
        parcourir(6)
        photo("182-programme-bas")
        retour()
    }

    /// La recherche s’ouvre avec son clavier. Ses résultats restent tant qu’on ne la ferme pas ; la fermer ramène là où l’on était, page ouverte comprise.
    func testRecherche() {
        ouvrir()
        accueilPret()
        let champ = a.searchFields.firstMatch, clavier = a.keyboards.firstMatch
        func chercher(_ mots: String, ligne: UInt = #line) {
            onglet("Recherche")
            present(clavier, "le clavier, dès l’arrivée", 12, ligne: ligne)
            attendre(1)
            if !mots.isEmpty { champ.typeText(mots) }
        }
        func restent(_ mots: String, _ e: XCUIElement, ligne: UInt = #line) {
            present(e, "les résultats de « \(mots) »", ligne: ligne)
            XCTAssertEqual(champ.value as? String, mots, "la recherche s’est effacée", line: ligne)
        }
        chercher("")
        photo("160-recherche")
        quitterRecherche(vers: "Accueil")
        photo("161-accueil")

        // Depuis une catégorie ouverte : les résultats défilent, une fiche s’ouvre et se referme, et la recherche est toujours là.
        onglet("Films")
        let film = bouton("Rue des Lampions"), serie = bouton("Les Marées, 2026")
        guard toucher(bouton("En 4K"), "catégorie de films", 20), present(film, "un film") else { return }
        chercher("mar")
        present(serie, "la série")
        photo("162-resultats")
        glisser(0.42, 0.27)
        XCTAssertTrue(clavier.waitForNonExistence(timeout: 8), "le clavier reste quand les résultats défilent")
        parcourir(4)
        restent("mar", serie)
        photo("163-resultats-defiles")
        for _ in 0..<2 { a.swipeDown(velocity: .fast) }
        attendre(1)
        toucher(serie, "Les Marées")
        photo("164-fiche", apres: 3)
        retour()
        restent("mar", serie)
        photo("165-retour-aux-resultats")
        quitterRecherche(vers: "Films")
        XCTAssertTrue(film.exists && film.isHittable, "la catégorie ouverte s’est perdue")
        photo("166-films")

        // Rien n’est retenu de ce que l’on a cherché. Puis une chaîne, regardée et refermée.
        chercher("")
        present(a.staticTexts["Que veux-tu regarder ?"].firstMatch, "une page vide")
        XCTAssertFalse(bouton("mar").exists, "la recherche d’avant est encore là")
        photo("167-rien-de-retenu")
        champ.typeText("hexa 4k")
        let chaine = bouton("HEXA, 4K")
        toucher(chaine, "une chaîne")
        attendre(5)
        fermerLecteur()
        restent("hexa 4k", chaine)
        photo("168-apres-la-chaine")
        quitterRecherche(vers: "Films")

        // Une catégorie choisie ici s’ouvre dans son onglet : c’est là que l’on revient ensuite.
        chercher("generales\n")
        toucher(bouton("Generales"), "une catégorie")
        let regle = a.descendants(matching: .any)["regle"].firstMatch
        present(regle, "la liste des chaînes", 12)
        photo("169-categorie")
        onglet("Recherche")
        photo("170-recherche-retrouvee", apres: 2)
        quitterRecherche(vers: "Direct")
        XCTAssertTrue(regle.exists, "la catégorie ouverte s’est perdue")
        photo("171-direct")

        // Une fiche ouverte depuis la recherche attend que l’on y revienne, sans clavier devant.
        chercher("mar\n")
        toucher(serie, "Les Marées")
        photo("172-fiche", apres: 3)
        onglet("Films")
        photo("173-films")
        onglet("Recherche")
        photo("174-fiche-retrouvee", apres: 3)
        XCTAssertFalse(clavier.exists, "le clavier s’ouvre devant la fiche")
    }

    func test7Film() {
        ouvrir()
        onglet("Recherche")
        let champ = a.searchFields.firstMatch
        guard toucher(champ, "champ de recherche", 20) else { return }
        champ.typeText("dernier mer\n")
        guard toucher(bouton("Le Dernier Méridien"), "Le Dernier Méridien") else { return }
        photo("40-film", apres: 4)
        if toucher(a.buttons["Version"].firstMatch, "version") {
            photo("40-film-versions", apres: 1.5)
            toucher(a.buttons["Fermer"].firstMatch, "fermer les versions")
            attendre(1)
        }
        // À la seconde chance, il est peut-être déjà là, et déjà commencé.
        if !a.buttons["Téléchargé"].firstMatch.exists, toucher(a.buttons["Télécharger"].firstMatch, "télécharger") { photo("41-film-telecharge", apres: 2) }
        a.swipeUp()
        photo("42-film-bas", apres: 2)
        a.swipeDown()
        attendre(1)
        let deja = a.buttons["Reprendre"].firstMatch
        toucher(deja.exists ? deja : a.buttons["Lecture"].firstMatch, "lecture")
        depart("le film")
        photo("43-film-lecture", apres: 2)
        attendre(3.5)
        point(0.85, 0.5).doubleTap()
        photo("44-film-saut", apres: 0.15)
        attendre(2)
        commandes()
        photo("45-film-commandes", apres: 0.8)
        suivi()
        // Au milieu : de quoi le retrouver dans « Reprendre ».
        a.descendants(matching: .any)["frise"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        attendre(2.5)
        XCTAssertEqual(minutage(), 100, accuracy: 20, "la frise ne mène pas au milieu")
        suivi()
        quitterEtRevenir("46-film-quitte")
        commandes()
        photo("46-film-retour", apres: 1)
        fermerLecteur()
        photo("46-film-reprendre", apres: 1)
        onglet("Accueil")
        photo("47-accueil-reprendre", apres: 3)
        let garde = a.buttons["Sur l’iPhone"].firstMatch
        descendre(vers: garde)
        photo("48-accueil-telecharges", apres: 0.8)
        if toucher(garde, "sur l’iPhone") { photo("49-telechargements", apres: 1.5) }
    }

    /// Une description en anglais : on la traduit une fois, et la page rouverte est déjà en français.
    func testTraduction() {
        let francais = "Deux sœurs traversent le désert, poursuivies par un hélicoptère qui ne se pose jamais."
        func fiche(_ mots: String, _ titre: String, _ traduction: String?) {
            ouvrir(traduction: traduction)
            onglet("Recherche")
            guard toucher(a.searchFields.firstMatch, "champ de recherche", 20) else { return }
            a.searchFields.firstMatch.typeText(mots)
            toucher(bouton(titre), titre)
        }
        fiche("cavale\n", "Cavale, 2024", francais)
        let traduire = a.buttons["Traduire en français"].firstMatch, texte = a.staticTexts[francais].firstMatch
        guard present(traduire, "le bouton de traduction", 15) else { return }
        photo("60-description-anglaise", apres: 1)
        traduire.tap()
        present(texte, "la description en français")
        XCTAssertFalse(traduire.exists, "le bouton de traduction reste là")
        photo("61-description-francaise", apres: 1)
        retour()
        toucher(bouton("Cavale, 2024"), "Cavale, de nouveau")
        present(texte, "la description déjà traduite")
        // Une description en français n’est jamais proposée à la traduction.
        fiche("perihel\n", "Périhélie, 2025", francais)
        attendre(3)
        XCTAssertFalse(traduire.exists, "une description en français est proposée à la traduction")
        // Le vrai traducteur d’Apple : absent d’un iPhone simulé, il ne doit rien casser.
        fiche("cavale\n", "Cavale, 2024", nil)
        photo("62-traducteur-apple", apres: 6)
        XCTAssertTrue(a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "Two sisters", "Deux s")).firstMatch.exists, "la description a disparu")
    }

    /// Un programme déjà passé, sur une chaîne que le fournisseur garde sept jours.
    func testRevoir() {
        ouvrir()
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie")
        attendre(2)
        bouton("Hexa").press(forDuration: 2)
        guard toucher(a.buttons["Programme"].firstMatch, "programme"), toucher(a.buttons["À revoir"].firstMatch, "à revoir") else { return }
        let passe = a.buttons.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{2}:[0-9]{2}, .+")).firstMatch
        present(passe, "un programme passé", 20)
        photo("57-a-revoir", apres: 1)
        toucher(passe, "un programme passé")
        attendre(6)
        XCTAssertFalse(parVlc(), "un replay en HLS se lit avec le lecteur d’Apple")
        suivi()
        commandes()
        photo("58-revoir-lecture", apres: 0.5)
        fermerLecteur()
    }

    /// Un épisode, plus vite, jusqu’à son générique ; puis le suivant s’enchaîne tout seul.
    func testSerie() {
        ouvrir()
        onglet("Recherche")
        let champ = a.searchFields.firstMatch
        guard toucher(champ, "champ de recherche", 20) else { return }
        champ.typeText("les mar\n")
        // L’année entière : « Les Marées, 20:02 », c’est aussi un programme de ce soir.
        guard toucher(bouton("Les Marées, 2026"), "Les Marées") else { return }
        // À la seconde chance, il a déjà été vu : le grand bouton propose alors le deuxième.
        let grand = a.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "S1 É1")).firstMatch, ligne = a.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "1. L’île")).firstMatch
        guard present(ligne, "les épisodes", 30), toucher(grand.exists ? grand : ligne, "premier épisode") else { return }
        photo("90-episode", apres: 6)
        XCTAssertFalse(parVlc(), "un MP4 se lit avec le lecteur d’Apple")
        suivi()
        choisir("Vitesse", "1,5×")
        dit("Vitesse", "1,5×")
        photo("91-episode-vitesse", apres: 1)
        XCTAssertGreaterThan(allure(), 1.2, "la vidéo ne va pas plus vite")
        // Pendant le générique, le suivant est à un geste.
        toucherFrise(0.81)
        present(a.buttons["Épisode suivant"].firstMatch, "épisode suivant", 20)
        photo("92-episode-generique", apres: 0.5)
        toucherFrise(0.96)
        // L’annonce ne reste que huit secondes : une machine lente peut la manquer.
        if a.buttons["Lire l’épisode suivant"].firstMatch.waitForExistence(timeout: 30) { photo("93-episode-fin", apres: 0.2) }
        // Sans rien toucher, il démarre, à la même vitesse.
        guard present(a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "S1 É2")).firstMatch, "le deuxième épisode", 40) else { return }
        photo("94-episode-2", apres: 5)
        XCTAssertGreaterThan(allure(), 1.2, "la vitesse n’a pas suivi")
        toucherFrise(0.5)
        attendre(2.5)
        suivi()
        fermerLecteur()
        present(bouton("Reprendre S1 É2"), "reprendre le deuxième épisode")
        photo("95-serie-reprendre", apres: 1)
        onglet("Accueil")
        photo("96-accueil-serie", apres: 3)
    }

    // MARK: Groupes

    /// « Garder uniquement EU et AR » : le reste disparaît des listes et de la recherche, l’appli s’en souvient, et tout revient d’un geste.
    func testGroupes() {
        func pastille(_ nom: String) -> XCUIElement { a.buttons[nom].firstMatch }
        func groupe(_ nom: String) -> XCUIElement { a.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(nom), ")).firstMatch }
        ouvrir()
        onglet("Direct")
        present(pastille("VIP"), "pastille VIP", 20)
        guard toucher(a.buttons["Affichage"].firstMatch, "affichage"), toucher(a.buttons["Groupes affichés"].firstMatch, "groupes affichés") else { return }
        photo("18-groupes", apres: 2.5)
        toucher(groupe("EU"), "groupe EU")
        toucher(groupe("AR"), "groupe AR")
        present(a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Tu gardes EU et AR.")).firstMatch, "ce que l’on garde")
        photo("18-groupes-choisis", apres: 1.2)
        retour()
        XCTAssertTrue(pastille("VIP").waitForNonExistence(timeout: 20), "VIP est toujours là")
        present(pastille("EU"), "pastille EU")
        present(pastille("AR"), "pastille AR")
        photo("19-direct-eu-ar", apres: 1)
        onglet("Recherche")
        let champ = a.searchFields.firstMatch
        if toucher(champ, "champ de recherche", 20) {
            // Une catégorie du groupe VIP.
            champ.typeText("soirees de matchs")
            present(a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Rien pour")).firstMatch, "rien hors des groupes gardés")
            photo("19-recherche-groupes", apres: 1)
        }
        ouvrir()
        onglet("Direct")
        present(pastille("EU"), "pastille EU", 20)
        XCTAssertFalse(pastille("VIP").exists, "le choix est oublié")
        guard toucher(a.buttons["Affichage"].firstMatch, "affichage"), toucher(a.buttons["Groupes affichés"].firstMatch, "groupes affichés") else { return }
        // Les films ont leur propre choix.
        toucher(a.segmentedControls.buttons["Films"].firstMatch, "groupes de films")
        photo("19-groupes-films", apres: 2.5)
        toucher(a.segmentedControls.buttons["Direct"].firstMatch, "groupes de chaînes")
        toucher(a.buttons["Tout afficher"].firstMatch, "tout afficher")
        retour()
        XCTAssertTrue(pastille("VIP").waitForExistence(timeout: 20), "tout n’est pas revenu")
        photo("19-direct-tout-revenu", apres: 1)
    }

    // MARK: Présentations

    /// Colonnes et mosaïque dans chaque onglet, depuis son bouton ou les réglages ; le choix tient après une relance.
    func testPresentations() {
        func presenter(_ nom: String, ligne: UInt = #line) {
            toucher(a.buttons["Affichage"].firstMatch, "affichage", 20, ligne: ligne)
            toucher(a.buttons[nom].firstMatch, "présentation \(nom)", ligne: ligne)
            attendre(1.5)
        }
        func reglage() {
            onglet("Accueil")
            toucher(a.buttons["Réglages"].firstMatch, "réglages", 20)
            toucher(commence("Présentation"), "présentation")
            present(a.buttons["Direct, Liste"].firstMatch, "les présentations du direct")
        }
        ouvrir()
        onglet("Direct")
        present(a.buttons["EU"].firstMatch, "pastille EU", 20)
        toucher(a.buttons["Affichage"].firstMatch, "affichage")
        photo("100-affichage", apres: 1)
        toucher(a.buttons["Colonnes"].firstMatch, "colonnes")
        // Les catégories et les chaînes, ensemble.
        present(commence("Generales, 48"), "les catégories à gauche")
        present(commence("UNE, 4K"), "les chaînes à droite")
        photo("101-direct-colonnes", apres: 3)
        toucher(commence("Cuisine, "), "une autre catégorie")
        XCTAssertTrue(commence("UNE, 4K").waitForNonExistence(timeout: 8), "les chaînes n’ont pas changé")
        photo("102-direct-colonnes-cuisine", apres: 3)
        toucher(a.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "changer de pays")).firstMatch, "pays")
        photo("103-direct-colonnes-pays", apres: 1)
        toucher(a.buttons["VIP"].firstMatch, "VIP")
        photo("103-direct-colonnes-vip", apres: 3)
        presenter("Mosaïque")
        photo("104-direct-mosaique", apres: 2)
        toucher(commence("Generales, 48"), "catégorie")
        present(commence("DEUX, 4K"), "les logos")
        photo("105-chaines-mosaique", apres: 3)
        // Le menu de la case que l’on tient, pas celui de sa voisine.
        commence("DEUX, 4K").press(forDuration: 2)
        photo("106-chaines-mosaique-menu", apres: 0.8)
        if toucher(a.buttons["Programme"].firstMatch, "programme") {
            present(a.staticTexts["DEUX"].firstMatch, "le programme de la chaîne tenue")
            photo("106-chaines-mosaique-programme", apres: 2)
            retour()
        }
        // Une autre présentation, sans quitter la catégorie.
        presenter("Liste")
        present(commence("1, UNE"), "la liste, dans la même catégorie")
        presenter("Mosaïque")
        for (o, categorie) in [("Films", "En 4K"), ("Séries", "Drame")] {
            onglet(o)
            presenter("Colonnes")
            photo("107-\(o.lowercased())-colonnes", apres: 3)
            presenter("Mosaïque")
            photo("108-\(o.lowercased())-mosaique", apres: 3)
            toucher(commence(categorie), "catégorie \(categorie)")
            photo("109-\(o.lowercased())-affiches", apres: 3)
        }
        reglage()
        photo("110-presentation", apres: 2)
        for o in ["Direct", "Films", "Séries"] { XCTAssertTrue(a.buttons["\(o), Mosaïque"].firstMatch.isSelected, "\(o) : le réglage ne suit pas l’onglet") }
        toucher(a.buttons["Direct, Colonnes"].firstMatch, "colonnes, dans les réglages")
        photo("111-presentation-choisie", apres: 1)
        ouvrir()
        onglet("Direct")
        present(commence("Generales, 48"), "les catégories à gauche", 20)
        present(commence("UNE, 4K"), "le choix est oublié", 10)
        // La suite des essais se fait en liste.
        reglage()
        for o in ["Direct", "Films", "Séries"] { toucher(a.buttons["\(o), Liste"].firstMatch, "\(o) en liste") }
        XCTAssertTrue(a.buttons["Séries, Liste"].firstMatch.isSelected, "la liste n’est pas revenue")
    }

    // MARK: Portrait

    /// On tient l’iPhone debout, et les vidéos s’ouvrent ainsi : l’image en haut de l’écran, et la suite dessous, les chaînes, des films proches ou les épisodes.
    func testDebout() {
        XCUIDevice.shared.orientation = .portrait
        ouvrir(couche: false, lente: true)
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie", 20)
        attendre(2)
        toucher(bouton("1, UNE"), "chaîne")
        sens(false, "la première chaîne")
        depart("la première chaîne", debout: true)
        photo("120-debout-chaine", apres: 2)
        // Une autre chaîne, sans quitter l’image.
        toucher(commence("HEXA, 4K"), "une autre chaîne")
        present(a.staticTexts["HEXA"].firstMatch, "la chaîne choisie", 12)
        photo("121-debout-autre-chaine", apres: 6)
        XCTAssertTrue(commence("HEXA, 4K").isSelected, "la liste ne montre pas la chaîne choisie")
        choisir("Image", "VLC", garder: "122-debout-image")
        photo("122-debout-vlc", apres: 8)
        XCTAssertTrue(parVlc(8), "VLC n’a pas pris la suite")
        tourner(debout: false)
        photo("123-debout-puis-couche", apres: 1)
        // L’iPhone que l’on tourne dans la main.
        XCUIDevice.shared.orientation = .landscapeLeft
        attendre(1.5)
        XCUIDevice.shared.orientation = .portrait
        sens(false, "l’iPhone redressé")
        photo("124-tourne-debout", apres: 1)
        XCUIDevice.shared.orientation = .landscapeRight
        sens(true, "l’iPhone couché")
        photo("124-tourne-couche", apres: 1)
        XCUIDevice.shared.orientation = .portrait
        sens(false, "l’iPhone redressé, de nouveau")
        fermerLecteur()
        photo("125-debout-ferme", apres: 1)

        // Un film : le bouton n’avait couché que la chaîne, il s’ouvre debout.
        // Le film, et non le programme du même nom à la télé.
        film("dernier mer\n", "Le Dernier Méridien, 2026")
        sens(false, "le film")
        depart("le film debout", debout: true)
        photo("126-debout-film", apres: 2)
        commandes()
        suivi()
        toucherFrise(0.5)
        attendre(2.5)
        XCTAssertEqual(minutage(), 100, accuracy: 20, "la frise ne mène pas au milieu")
        tourner(debout: false)
        photo("127-debout-film-couche", apres: 1)
        tourner(debout: true)
        sansCommandes()
        photo("127-debout-film-seul", apres: 1)
        // Un film proche : sa page s’ouvre, et celui-ci continue en bas.
        let proches = a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Dans l")).firstMatch
        if present(proches, "des films proches", 20) {
            a.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 72, dy: proches.frame.maxY + 70)).tap()
            rangee("le film, sous une autre page")
            photo("127-debout-film-proche", apres: 1)
            toucher(a.buttons["Arrêter la vidéo"].firstMatch, "arrêter la vidéo")
        }

        // Un épisode, après une relance.
        ouvrir(couche: false)
        onglet("Recherche")
        guard toucher(a.searchFields.firstMatch, "champ de recherche", 20) else { return }
        a.searchFields.firstMatch.typeText("les mar\n")
        guard toucher(bouton("Les Marées, 2026"), "Les Marées") else { return }
        guard toucher(commence("1. L’île"), "premier épisode", 30) else { return }
        attendre(3)
        sens(false, "l’épisode")
        photo("128-debout-episode", apres: 4)
        toucher(commence("2. "), "deuxième épisode")
        present(a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "S1 É2")).firstMatch, "le deuxième épisode", 12)
        photo("129-debout-autre-episode", apres: 5)
        commandes()
        toucherFrise(0.96)
        // L’annonce ne reste que huit secondes : une machine lente peut la manquer.
        if a.buttons["Lire l’épisode suivant"].firstMatch.waitForExistence(timeout: 30) { photo("130-debout-suivant", apres: 0.2) }
        present(a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "S1 É3")).firstMatch, "le troisième épisode", 40)
        attendre(3)
        fermerLecteur()
        photo("131-debout-ferme", apres: 1)
    }

    /// Attend que l’écran ait pris ce sens. Debout, l’image est en haut et prend toute la largeur.
    private func sens(_ couche: Bool, _ quoi: String, ligne: UInt = #line) {
        let limite = Date().addingTimeInterval(20)
        while (a.frame.width > a.frame.height) != couche, Date() < limite { attendre(0.3) }
        XCTAssertEqual(a.frame.width > a.frame.height, couche, "\(quoi) : l’écran n’est pas dans le bon sens", line: ligne)
        attendre(1.5)
        guard !couche, present(video, "\(quoi) : l’image", ligne: ligne) else { return }
        // Le lecteur monte peut-être encore.
        while abs(video.frame.minY - 62) > 2, Date() < limite { attendre(0.3) }
        XCTAssertEqual(video.frame.width, a.frame.width, accuracy: 1, "\(quoi) : l’image ne prend pas toute la largeur", line: ligne)
        XCTAssertEqual(video.frame.height, a.frame.width * 9 / 16, accuracy: 2, "\(quoi) : l’image n’est pas en 16/9", line: ligne)
        XCTAssertEqual(video.frame.minY, 62, accuracy: 2, "\(quoi) : l’image n’est pas en haut", line: ligne)
    }
    private func tourner(debout: Bool, ligne: UInt = #line) {
        commandes(ligne: ligne)
        toucher(a.buttons[debout ? "Passer en portrait" : "Plein écran"].firstMatch, debout ? "passer en portrait" : "plein écran", ligne: ligne)
        sens(!debout, "le bouton", ligne: ligne)
    }

    // MARK: Boutons de la vidéo

    /// Ce que dit un bouton de la vidéo : « Français », « 1,5× ».
    private func dit(_ nom: String, _ voulu: String, _ delai: Double = 12, ligne: UInt = #line) {
        let b = a.buttons[nom].firstMatch, limite = Date().addingTimeInterval(delai)
        guard present(b, "le bouton « \(nom) »", delai, ligne: ligne) else { return }
        while b.value as? String != voulu, Date() < limite { attendre(0.4) }
        XCTAssertEqual(b.value as? String, voulu, "le bouton « \(nom) »", line: ligne)
    }
    /// Ouvre le menu d’un bouton, et y suit ce chemin. Sans chemin, il reste ouvert.
    private func choisir(_ nom: String, _ chemin: String..., garder: String? = nil, ligne: UInt = #line) {
        if couchee { commandes(ligne: ligne) }
        guard toucher(a.buttons[nom].firstMatch, "le bouton « \(nom) »", ligne: ligne) else { return }
        attendre(0.9)
        if let garder { photo(garder, apres: 0.3) }
        for mot in chemin {
            let l = a.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", mot))
            guard present(l.firstMatch, "« \(mot) » dans le menu « \(nom) »", ligne: ligne) else { return }
            // Un sous-menu passe devant celui d’où il vient.
            (l.allElementsBoundByIndex.last { $0.isHittable } ?? l.firstMatch).tap()
            attendre(0.9)
        }
    }
    private func film(_ mots: String, _ fiche: String, ligne: UInt = #line) {
        onglet("Recherche")
        guard toucher(a.searchFields.firstMatch, "champ de recherche", 20, ligne: ligne) else { return }
        a.searchFields.firstMatch.typeText(mots)
        guard toucher(bouton(fiche), fiche, ligne: ligne) else { return }
        attendre(2)
        // Commencé, ou déjà vu jusqu’au bout, il ne porte pas le même nom.
        let deja = ["Reprendre", "Revoir"].map { a.buttons[$0].firstMatch }.first(where: \.exists)
        toucher(deja ?? a.buttons["Lecture"].firstMatch, "lecture", ligne: ligne)
    }

    /// Un bouton par réglage de la vidéo, chacun avec son menu ; et la langue voulue partout, choisie dans la vidéo ou dans les réglages.
    func testBoutons() {
        XCUIDevice.shared.orientation = .portrait
        ouvrir(couche: false)
        film("dernier mer\n", "Le Dernier Méridien, 2026")
        sens(false, "le film")
        depart("le film", debout: true)
        // À la seconde chance, ce que le premier essai avait choisi s’efface.
        choisir("Langue", "Langue par défaut", "Français", garder: "170-menu-langue")
        choisir("Sous-titres", "Sous-titres par défaut", "Si besoin")
        dit("Langue", "Français")
        dit("Sous-titres", "Sans")
        photo("171-boutons-film", apres: 1)
        for (i, nom) in ["Sous-titres", "Version", "Vitesse"].enumerated() {
            choisir(nom, garder: "172-menu-\(i + 1)")
            point(0.5, 0.96).tap()
            attendre(0.9)
        }
        choisir("Langue", "Langue par défaut")
        photo("172-menu-par-defaut", apres: 0.5)
        point(0.5, 0.96).tap()
        attendre(0.9)
        // En anglais, le français s’écrit de lui-même.
        choisir("Langue", "Anglais")
        dit("Langue", "Anglais")
        dit("Sous-titres", "Français")
        photo("173-boutons-anglais-1", apres: 2.5)
        photo("173-boutons-anglais-2", apres: 1)
        choisir("Vitesse", "1,5×")
        dit("Vitesse", "1,5×")
        // Couché, les mêmes boutons sont posés sur l’image.
        tourner(debout: false)
        photo("174-boutons-couche", apres: 1)
        choisir("Sous-titres", "Sans", garder: "175-menu-couche")
        dit("Sous-titres", "Sans")
        // Partout, l’anglais : un autre film s’ouvre ainsi, sans y toucher.
        choisir("Langue", "Langue par défaut", "Anglais", garder: "175-menu-couche-langue")
        dit("Langue", "Anglais")
        fermerLecteur()
        ouvrir(couche: false)
        film("perihel\n", "Périhélie, 2025")
        sens(false, "un autre film")
        depart("un autre film", debout: true)
        if a.buttons["Langue"].firstMatch.waitForExistence(timeout: 10) {} else { choisir("Version", "4K") }
        dit("Langue", "Anglais", 20)
        dit("Sous-titres", "Sans")
        photo("176-autre-film-anglais", apres: 0.5)
        // Les réglages, pendant que la vidéo continue en bas.
        rangerEnBas("l’autre film")
        onglet("Accueil")
        toucher(a.buttons["Réglages"].firstMatch, "réglages", 20)
        descendre(vers: commence("Langue, "))
        photo("177-reglages-langue", apres: 1)
        toucher(commence("Langue, "), "la langue par défaut")
        photo("177-reglages-langues", apres: 1)
        toucher(a.buttons["Français"].firstMatch, "français")
        photo("177-reglages-francais", apres: 1)
        toucher(barre, "la barre")
        sens(false, "le film rouvert")
        dit("Langue", "Français", 20)
        fermerLecteur()

        // Une chaîne n’a que ce qui la concerne.
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie", 20)
        attendre(2)
        toucher(bouton("1, UNE"), "chaîne")
        sens(false, "la chaîne")
        depart("la chaîne", debout: true)
        photo("178-boutons-chaine", apres: 2)
        XCTAssertFalse(a.buttons["Vitesse"].firstMatch.exists, "un direct n’a pas de vitesse")
        choisir("Image", garder: "178-menu-image")
        point(0.5, 0.96).tap()
        attendre(0.9)
        tourner(debout: false)
        photo("179-boutons-chaine-couchee", apres: 1)
        fermerLecteur()
    }

    // MARK: Format de l’image

    /// La part de sa place que l’image couvre, commandes cachées : autour, tout est noir.
    private var couverture: (largeur: Double, hauteur: Double) {
        guard let g = XCUIScreen.main.screenshot().image.cgImage else { return (0, 0) }
        let couche = couchee, k = CGFloat(g.width) / min(a.frame.width, a.frame.height), n = 200
        // Couché, la photo reste rangée debout.
        let place = couche ? CGRect(x: 0, y: 0, width: g.width, height: g.height) : video.frame.applying(CGAffineTransform(scaleX: k, y: k))
        guard let m = g.cropping(to: place) else { return (0, 0) }
        var p = [UInt8](repeating: 0, count: n * n * 4)
        p.withUnsafeMutableBytes { o in
            let c = CGContext(data: o.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.draw(m, in: CGRect(x: 0, y: 0, width: n, height: n))
        }
        let vives = (0..<n * n).filter { i in p[(i * 4)..<(i * 4 + 3)].contains { $0 > 20 } }
        func part(_ l: [Int]) -> Double {
            guard let debut = l.min(), let fin = l.max() else { return 0 }
            return Double(fin - debut + 1) / Double(n)
        }
        let x = part(vives.map { $0 % n }), y = part(vives.map { $0 / n })
        return couche ? (y, x) : (x, y)
    }
    /// L’image finit par couvrir cette part de la largeur, et toute la hauteur. Elle doit y rester : elle passe parfois par la bonne forme, puis reprend celle d’avant.
    private func couvre(_ voulue: Double, _ nom: String, ligne: UInt = #line) {
        sansCommandes()
        let limite = Date().addingTimeInterval(20)
        var c = couverture, vues = [c], bonnes = 0
        while bonnes < 6, Date() < limite {
            bonnes = abs(c.largeur - voulue) <= 0.02 && c.hauteur >= 0.98 ? bonnes + 1 : 0
            attendre(0.2)
            c = couverture
            vues.append(c)
        }
        photo(nom, apres: 0)
        print("MESURE \(nom) : \(vues.map { "\($0.largeur)×\($0.hauteur)" }.joined(separator: " "))")
        XCTAssertEqual(c.largeur, voulue, accuracy: 0.02, "\(nom) : la largeur de l’image", line: ligne)
        XCTAssertGreaterThanOrEqual(c.hauteur, 0.98, "\(nom) : la hauteur de l’image", line: ligne)
    }

    /// Couché, l’écran fait 956 sur 440 : une image 16/9 en couvre 82 %, une 4/3 61 %. Debout, sa place est en 16/9.
    private static let (large, carre, carreDebout) = (0.818, 0.614, 0.75)

    /// Chaque format montre ce qu’il annonce, et chaque chaîne retient le sien.
    func testFormat() {
        XCUIDevice.shared.orientation = .portrait
        ouvrir()
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie", 20)
        attendre(2)
        toucher(bouton("1, UNE"), "chaîne")
        depart("la chaîne")
        // À la seconde chance, elle garde le format du premier essai.
        choisir("Format", "Entière", garder: "190-menu-format")
        couvre(Self.large, "191-direct-entiere")
        choisir("Format", "Étirer")
        dit("Format", "Étirer")
        couvre(1, "191-direct-etirer")
        choisir("Format", "Remplir")
        dit("Format", "Remplir")
        couvre(1, "191-direct-remplir")
        choisir("Format", "4:3")
        dit("Format", "4:3")
        couvre(Self.carre, "191-direct-carre")
        // Deux doigts, ou les flèches, remplissent l’écran puis rendent à l’image le format qu’elle avait.
        video.pinch(withScale: 2, velocity: 2)
        couvre(1, "192-deux-doigts-ecartes")
        video.pinch(withScale: 0.5, velocity: -2)
        couvre(Self.carre, "192-deux-doigts-serres")
        commandes()
        toucher(a.buttons["Remplir l’écran"].firstMatch, "remplir l’écran")
        dit("Format", "Remplir")
        couvre(1, "192-fleches-remplir")
        commandes()
        toucher(a.buttons["Image entière"].firstMatch, "image entière")
        dit("Format", "4:3")
        // La chaîne d’à côté n’a rien demandé.
        toucher(a.buttons["Chaîne suivante"].firstMatch, "chaîne suivante")
        dit("Format", "Entière")
        couvre(Self.large, "193-autre-chaine")
        fermerLecteur()

        // L’appli relancée n’a rien oublié.
        ouvrir(couche: false)
        onglet("Direct")
        if !bouton("1, UNE").waitForExistence(timeout: 3) { toucher(bouton("Generales"), "catégorie", 20) }
        attendre(2)
        toucher(bouton("1, UNE"), "chaîne")
        sens(false, "la chaîne")
        depart("la chaîne, debout", debout: true)
        dit("Format", "4:3")
        couvre(Self.carreDebout, "194-direct-debout")
        fermerLecteur()
    }

    /// Les mêmes formats avec VLC, qui doit suivre quand l’écran tourne, et sans attendre l’image suivante.
    func testVlcFormat() {
        // Le film ne dure que trois minutes, et reprend là où l’essai d’avant l’a laissé.
        func auDebut() {
            commandes()
            toucherFrise(0.02)
            attendre(3)
        }
        XCUIDevice.shared.orientation = .portrait
        ouvrir(couche: false)
        film("dernier mer\n", "Le Dernier Méridien, 2026")
        sens(false, "le film")
        depart("le film", debout: true)
        auDebut()
        choisir("Sous-titres", "Anglais")
        choisir("Format", "4:3", garder: "195-vlc-menu")
        dit("Format", "4:3")
        couvre(Self.carreDebout, "195-vlc-debout")
        tourner(debout: false)
        couvre(Self.carre, "195-vlc-carre")
        choisir("Format", "Étirer", garder: "195-vlc-menu-couche")
        couvre(1, "195-vlc-etirer")
        tourner(debout: true)
        couvre(1, "195-vlc-etirer-debout")
        choisir("Format", "Entière")
        couvre(1, "195-vlc-entiere-debout")
        auDebut()
        tourner(debout: false)
        couvre(Self.large, "195-vlc-entiere")
        choisir("Format", "Remplir")
        couvre(1, "195-vlc-remplir")
        // En pause, plus aucune image n’arrive : celle que l’on voit change quand même de forme.
        commandes()
        toucher(a.buttons["Pause"].firstMatch, "pause")
        choisir("Format", "4:3")
        couvre(Self.carre, "196-vlc-pause-carre")
        choisir("Format", "Entière")
        couvre(Self.large, "196-vlc-pause-entiere")
        fermerLecteur()
    }

    // MARK: Son et luminosité

    /// Monte ou descend, en restant d’abord appuyé ou d’un geste vif. Rend ce que montrait la jauge à la fin.
    private func regler(_ x: Double, de: Double, a vers: Double, vif: Bool = false, _ nom: String) -> Double? {
        let r = Rafale()
        point(x, de).press(forDuration: vif ? 0.02 : 1.8, thenDragTo: point(x, vers), withVelocity: vif ? 700 : 170, thenHoldForDuration: 4)
        let l = r.finir(), couche = couchee
        for (i, p) in l.enumerated() { Self.ranger(p, "\(nom)-\(i + 1)") }
        let n = l.map { niveau($0, couche: couche) }
        print("MESURE \(nom) : \(n.map { $0.map { String(format: "%.2f", $0) } ?? "rien" }.joined(separator: " ")) ; luminosité de l’écran : \(UIScreen.main.brightness)")
        return n.compactMap(\.self).last
    }
    /// Ce que montre la jauge sur cette photo, de 0 à 1 ; rien si elle n’y est pas.
    private func niveau(_ photo: Data, couche: Bool) -> Double? {
        guard let g = UIImage(data: photo)?.cgImage else { return nil }
        let l = g.width, h = g.height, k = Double(l) / 440
        var p = [UInt8](repeating: 0, count: l * h * 4)
        p.withUnsafeMutableBytes { m in
            let c = CGContext(data: m.baseAddress, width: l, height: h, bitsPerComponent: 8, bytesPerRow: l * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.draw(g, in: CGRect(x: 0, y: 0, width: l, height: h))
        }
        // Couché, la photo reste rangée debout : elle a tourné dans un sens ou dans l’autre, selon le côté où l’iPhone penche.
        for sens in couche ? [1, 2] : [0] {
            func blanc(_ x: Double, _ y: Double) -> Bool {
                let (u, v) = sens == 0 ? (x, y) : sens == 1 ? (440 - y, x) : (y, 956 - x)
                let i = (min(h - 1, max(0, Int(v * k))) * l + min(l - 1, max(0, Int(u * k)))) * 4
                return p[i] > 225 && p[i + 1] > 225 && p[i + 2] > 225
            }
            let x = couche ? 478.0 : 220, y = couche ? 43.0 : 99
            // Son icône d’abord, puis la barre à sa droite.
            let icone = (0..<28).reduce(0) { n, i in n + (-10...10).count(where: { blanc(x - 90 + Double(i), y + Double($0)) }) }
            if icone > 30 { return Double((0..<140).count(where: { blanc(x - 49 + Double($0), y) })) / 140 }
        }
        return nil
    }

    /// Couché, on monte ou on descend sur l’image : à droite le son, à gauche la luminosité. Le geste ne fait rien d’autre.
    func testDoigt() {
        XCUIDevice.shared.orientation = .portrait
        ouvrir(couche: false)
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie", 20)
        attendre(2)
        toucher(bouton("1, UNE"), "chaîne")
        sens(false, "la chaîne")
        depart("la chaîne", debout: true)
        sansCommandes()
        func rienDAutre(_ quoi: String, ligne: UInt = #line) {
            attendre(1.5)
            XCTAssertTrue(video.exists, "\(quoi) : le lecteur s’est fermé", line: ligne)
            XCTAssertFalse(a.buttons["Fermer"].firstMatch.exists, "\(quoi) : les commandes se sont montrées", line: ligne)
            XCTAssertTrue(bouge(libre), "\(quoi) : l’image est figée", line: ligne)
        }
        // Debout, le doigt ne règle rien, même en restant appuyé.
        XCTAssertNil(regler(0.85, de: 0.3, a: 0.03, "180-son-debout"), "le son se règle debout")
        rienDAutre("à droite, debout")
        XCTAssertNil(regler(0.15, de: 0.3, a: 0.03, vif: true, "181-lumiere-debout"), "la luminosité se règle debout")
        rienDAutre("à gauche, debout")
        sens(false, "après les gestes")
        tourner(debout: false)
        sansCommandes()
        XCTAssertLessThan(regler(0.85, de: 0.15, a: 0.95, "182-son-couche") ?? 1, 0.03, "le son ne baisse pas")
        rienDAutre("le son, couché")
        // Sans rester appuyé, comme on le fait d’instinct.
        XCTAssertGreaterThan(regler(0.85, de: 0.9, a: 0.1, vif: true, "182-son-couche-vif") ?? 0, 0.97, "le son ne monte pas d’un geste vif")
        rienDAutre("le son, d’un geste vif")
        XCTAssertLessThan(regler(0.15, de: 0.12, a: 0.92, vif: true, "183-lumiere-couche-vif") ?? 1, 0.03, "la luminosité ne baisse pas d’un geste vif")
        rienDAutre("la luminosité, d’un geste vif")
        XCTAssertGreaterThan(regler(0.15, de: 0.9, a: 0.1, "183-lumiere-couche") ?? 0, 0.97, "la luminosité ne monte pas, couché")
        rienDAutre("la luminosité, couchée")
        commandes()
        present(a.staticTexts["UNE"].firstMatch, "la même chaîne qu’avant les gestes")
        // Par-dessus les commandes aussi, qui s’effacent le temps du geste.
        XCTAssertGreaterThan(regler(0.85, de: 0.62, a: 0.02, "184-son-commandes") ?? 0, 0.9, "le son ne monte pas devant les commandes")
        present(a.buttons["Fermer"].firstMatch, "les commandes au retour")
        // Les chaînes ne changent plus qu’avec leurs boutons.
        toucher(a.buttons["Chaîne suivante"].firstMatch, "chaîne suivante")
        commandes()
        present(a.staticTexts["DEUX"].firstMatch, "la chaîne suivante", 12)
        fermerLecteur()

        // Les commandes s’effacent d’elles-mêmes, mais pas sous un menu ouvert.
        ouvrir(patience: 7)
        onglet("Direct")
        toucher(bouton("1, UNE").exists ? bouton("1, UNE") : bouton("Generales"), "catégorie", 20)
        attendre(2)
        if !couchee { toucher(bouton("1, UNE"), "chaîne") }
        depart("la chaîne, de nouveau")
        // Le robot est parfois plus lent qu’elles : il s’y reprend.
        for _ in 0..<4 where !commence("VLC").exists {
            commandes()
            let b = a.buttons["Image"].firstMatch
            if b.exists { b.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
            attendre(1)
        }
        attendre(13)
        XCTAssertTrue(commence("VLC").exists, "le menu s’est refermé tout seul")
        photo("185-menu-qui-attend", apres: 0.2)
        point(0.5, 0.06).tap()
        let limite = Date().addingTimeInterval(40)
        while a.buttons["Fermer"].firstMatch.exists, Date() < limite { attendre(1) }
        XCTAssertFalse(a.buttons["Fermer"].firstMatch.exists, "les commandes ne s’effacent plus")
        fermerLecteur()
    }

    /// Sans rien régler, une vidéo s’ouvre couchée. L’option coupée, elle s’ouvre comme on tient l’iPhone.
    func testPaysage() {
        let option = "Toujours ouvrir en paysage"
        XCUIDevice.shared.orientation = .portrait
        ouvrir(couche: nil)
        func chaine(couchee: Bool, _ quoi: String, ligne: UInt = #line) {
            onglet("Direct")
            if !bouton("1, UNE").exists { toucher(bouton("Generales"), "catégorie", 20, ligne: ligne) }
            attendre(2)
            toucher(bouton("1, UNE"), "chaîne", ligne: ligne)
            sens(couchee, quoi, ligne: ligne)
            photo(couchee ? "186-paysage-au-depart" : "187-paysage-coupe", apres: 3)
            fermerLecteur(ligne: ligne)
        }
        chaine(couchee: true, "au départ")
        // Au second essai, elle est peut-être restée coupée : elle est remise à la fin.
        reglage(option, false)
        photo("188-reglage-paysage", apres: 0.5)
        chaine(couchee: false, "l’option coupée")
        reglage(option, true)
    }

    // MARK: Rangée en bas

    /// La vidéo rangée en bas, au-dessus des onglets.
    private var barre: XCUIElement { commence("Agrandir la vidéo") }
    private func glisser(_ de: Double, _ vers: Double, vitesse: CGFloat = 900, garder: Double = 0.1) {
        point(0.5, de).press(forDuration: 0.05, thenDragTo: point(0.5, vers), withVelocity: XCUIGestureVelocity(vitesse), thenHoldForDuration: garder)
    }
    /// Tire l’image vers le bas. Le doigt part du bouton du milieu, qui ne doit rien en faire.
    private func rangerEnBas(_ quoi: String, ligne: UInt = #line) {
        commandes(ligne: ligne)
        glisser(0.195, 0.75)
        rangee(quoi, ligne: ligne)
    }
    /// La barre est là, l’image y bouge, et le lecteur ne couvre plus rien.
    private func rangee(_ quoi: String, ligne: UInt = #line) {
        guard present(barre, "\(quoi) : la barre du bas", ligne: ligne) else { return }
        attendre(1.2)
        XCTAssertFalse(video.exists, "\(quoi) : le lecteur couvre encore l’écran", line: ligne)
        XCTAssertTrue(a.buttons["Pause"].firstMatch.waitForExistence(timeout: 8), "\(quoi) : la vidéo s’est arrêtée", line: ligne)
        XCTAssertTrue(eclaire([(0.09, 0.855), (0.17, 0.872), (0.25, 0.89), (0.09, 0.89), (0.25, 0.855)]), "\(quoi) : l’image rangée en bas est noire", line: ligne)
        XCTAssertTrue(bouge(CGRect(x: 0.07, y: 0.848, width: 0.2, height: 0.05)), "\(quoi) : l’image rangée en bas est figée", line: ligne)
    }
    /// Ce morceau de l’écran change-t-il d’un instant à l’autre ?
    private func bouge(_ zone: CGRect) -> Bool {
        func morceau() -> Data? {
            guard let g = XCUIScreen.main.screenshot().image.cgImage else { return nil }
            let l = CGFloat(g.width), h = CGFloat(g.height)
            return g.cropping(to: CGRect(x: zone.minX * l, y: zone.minY * h, width: zone.width * l, height: zone.height * h)).flatMap { UIImage(cgImage: $0).pngData() }
        }
        let avant = morceau()
        for _ in 0..<8 {
            attendre(1.5)
            if morceau() != avant { return true }
        }
        return false
    }

    /// Debout, l’image se tire vers le bas : elle continue au-dessus des onglets pendant que l’on se promène. Ce que l’on relance revient en grand, et reste debout.
    func testReduire() {
        XCUIDevice.shared.orientation = .portrait
        ouvrir()
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie", 20)
        attendre(2)
        toucher(bouton("1, UNE"), "chaîne")
        depart("la chaîne à ranger")
        XCUIDevice.shared.orientation = .landscapeLeft
        attendre(1.5)
        XCUIDevice.shared.orientation = .portrait
        sens(false, "l’iPhone redressé")
        // Un petit geste ne suffit pas.
        commandes()
        glisser(0.195, 0.27, vitesse: 150)
        attendre(1)
        sens(false, "le petit geste")
        XCTAssertTrue(a.buttons["Pause"].firstMatch.exists, "le petit geste a mis la vidéo en pause")
        let rafale = Rafale()
        glisser(0.195, 0.75, vitesse: 190, garder: 0.6)
        for (i, p) in rafale.finir().enumerated() { Self.ranger(p, "140-geste-\(i + 1)") }
        rangee("la chaîne")
        photo("141-rangee-chaines")
        // On se promène : la vidéo suit, et ne cache la fin d’aucune page.
        onglet("Films")
        photo("142-rangee-films", apres: 2)
        onglet("Recherche")
        photo("143-rangee-recherche", apres: 2)
        quitterRecherche(vers: "Films")
        onglet("Accueil")
        toucher(a.buttons["Réglages"].firstMatch, "réglages", 20)
        attendre(1)
        for _ in 0..<3 { a.swipeUp() }
        let fin = a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Version")).firstMatch
        if present(fin, "la fin des réglages") { XCTAssertLessThan(fin.frame.maxY, barre.frame.minY, "la barre cache la fin de la page") }
        photo("144-rangee-fin-de-page")
        rangee("après la promenade")
        // Une autre chaîne, alors que les vidéos s’ouvrent couchées : elle s’ouvre en grand, et debout.
        onglet("Direct")
        toucher(bouton("2, DEUX"), "une autre chaîne")
        sens(false, "la chaîne relancée")
        photo("145-relancee-debout", apres: 5)
        // Par le bouton, puis en touchant la barre.
        commandes()
        toucher(a.buttons["Ranger en bas"].firstMatch, "ranger en bas")
        rangee("par le bouton")
        toucher(barre, "la barre")
        sens(false, "la barre touchée")
        // Tirée vers le haut, elle s’ouvre ; vers le bas, elle s’arrête.
        rangerEnBas("la deuxième fois")
        glisser(0.872, 0.4)
        sens(false, "la barre tirée vers le haut")
        // Sans les commandes, le doigt tient l’image elle-même. Un coup sec suffit.
        sansCommandes()
        video.swipeDown(velocity: .fast)
        rangee("le coup sec")
        toucher(barre, "la barre")
        sens(false, "la barre touchée, de nouveau")
        sansCommandes()
        glisser(0.195, 0.6)
        rangee("l’image sans ses commandes")
        glisser(0.872, 0.96, vitesse: 500)
        XCTAssertTrue(barre.waitForNonExistence(timeout: 8), "la barre reste là")
        XCTAssertFalse(video.exists, "le lecteur s’est rouvert")
        photo("146-rangee-arretee", apres: 1)
        // Plus rien n’est rangé : la vidéo suivante s’ouvre couchée, comme le robot l’a demandé.
        toucher(bouton("1, UNE"), "une chaîne, après l’arrêt")
        sens(true, "la chaîne d’après")
        fermerLecteur()
    }

    /// Un film lu par VLC, puis un épisode : rangés en bas, ils avancent, et l’épisode suivant s’enchaîne sans rouvrir le lecteur.
    func testReduireFilms() {
        XCUIDevice.shared.orientation = .portrait
        ouvrir(couche: false)
        film("dernier mer\n", "Le Dernier Méridien, 2026")
        sens(false, "le film")
        depart("le film à ranger", debout: true)
        commandes()
        let avant = minutage()
        rangerEnBas("le film")
        photo("150-rangee-film")
        toucher(barre, "la barre")
        sens(false, "le film rouvert")
        commandes()
        XCTAssertGreaterThan(minutage(), avant + 2, "le film n’a pas avancé en bas")
        rangerEnBas("le film, de nouveau")
        toucher(a.buttons["Arrêter la vidéo"].firstMatch, "arrêter la vidéo")
        XCTAssertTrue(barre.waitForNonExistence(timeout: 8), "la barre reste là")
        photo("151-rangee-film-arrete", apres: 1)

        ouvrir(couche: false)
        onglet("Recherche")
        guard toucher(a.searchFields.firstMatch, "champ de recherche", 20) else { return }
        a.searchFields.firstMatch.typeText("les mar\n")
        guard toucher(bouton("Les Marées, 2026"), "Les Marées"), toucher(commence("1. L’île"), "premier épisode", 30) else { return }
        attendre(3)
        sens(false, "l’épisode")
        attendre(4)
        commandes()
        // Assez tôt pour que la barre soit en place avant la fin.
        toucherFrise(0.85)
        attendre(2)
        rangerEnBas("l’épisode")
        photo("152-rangee-episode", apres: 0.5)
        let limite = Date().addingTimeInterval(90)
        while !detail.hasPrefix("S1 É2"), Date() < limite {
            if detail.hasPrefix("L’épisode suivant") { photo("153-rangee-annonce", apres: 0) }
            attendre(1)
        }
        XCTAssertTrue(detail.hasPrefix("S1 É2"), "l’épisode suivant ne part pas : \(detail)")
        rangee("l’épisode suivant")
        photo("154-rangee-episode-suivant")
        toucher(barre, "la barre")
        sens(false, "l’épisode rouvert")
        tourner(debout: false)
        fermerLecteur()
    }
    /// Ce qui est écrit sous le titre, dans la barre.
    private var detail: String { barre.exists ? barre.value as? String ?? "" : "" }

    // MARK: Hors de l’appli

    /// Un interrupteur des réglages.
    private func reglage(_ nom: String, _ oui: Bool, ligne: UInt = #line) {
        onglet("Accueil")
        // La page est peut-être encore ouverte.
        if !a.navigationBars["Réglages"].firstMatch.exists { toucher(a.buttons["Réglages"].firstMatch, "réglages", 20, ligne: ligne) }
        let s = a.switches[nom].firstMatch
        descendre(vers: s)
        guard present(s, "le réglage « \(nom) »", ligne: ligne) else { return }
        if (s.value as? String == "1") != oui { s.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
        attendre(1)
        XCTAssertEqual(s.value as? String, oui ? "1" : "0", "le réglage n’a pas changé", line: ligne)
    }

    /// Sans le réglage, un film attend que l’on revienne. Avec lui, le son continue, et l’image reprend au retour, avec le lecteur d’Apple comme avec VLC.
    func testArrierePlan() {
        func absence(_ quoi: String, _ nom: String, continue oui: Bool, ligne: UInt = #line) {
            commandes(ligne: ligne)
            let avant = minutage(ligne: ligne), debut = Date()
            quitterEtRevenir(nom, pendant: 14)
            commandes(ligne: ligne)
            XCTAssertTrue(a.buttons[oui ? "Pause" : "Lecture"].firstMatch.waitForExistence(timeout: 8), oui ? "\(quoi) s’est arrêté hors de l’appli" : "\(quoi) a continué sans qu’on le demande", line: ligne)
            let avance = Double(minutage(ligne: ligne) - avant), dehors = Date().timeIntervalSince(debut)
            print("MESURE \(quoi) : \(Int(avance)) s de vidéo en \(Int(dehors)) s, dont l’absence")
            if oui { XCTAssertGreaterThan(avance, dehors * 0.6, "\(quoi) n’a pas avancé hors de l’appli", line: ligne) } else { XCTAssertLessThan(avance, dehors * 0.6, "\(quoi) a avancé hors de l’appli", line: ligne) }
            attendre(2)
            XCTAssertTrue(image, "\(quoi) : l’image ne revient pas", line: ligne)
            photo(nom + "-retour", apres: 0.5)
            if oui { suivi(ligne: ligne) }
        }
        func lancer(_ mots: String, _ fiche: String, _ quoi: String, ligne: UInt = #line, _ bouton: () -> XCUIElement) {
            onglet("Recherche")
            guard toucher(a.searchFields.firstMatch, "champ de recherche", 20, ligne: ligne) else { return }
            a.searchFields.firstMatch.typeText(mots)
            guard toucher(self.bouton(fiche), fiche, ligne: ligne) else { return }
            attendre(2)
            toucher(bouton(), quoi, 30, ligne: ligne)
            depart(quoi, ligne: ligne)
            attendre(2)
        }
        let episode = { self.commence("1. L’île") }
        let arrierePlan = "Lecture en arrière-plan"
        XCUIDevice.shared.orientation = .portrait
        ouvrir()
        reglage(arrierePlan, false)
        lancer("les mar\n", "Les Marées, 2026", "l’épisode qui attend", episode)
        absence("l’épisode", "160-attend", continue: false)
        fermerLecteur()

        ouvrir()
        reglage(arrierePlan, true)
        photo("161-reglage")
        lancer("les mar\n", "Les Marées, 2026", "l’épisode qui continue", episode)
        XCTAssertFalse(parVlc(), "un MP4 se lit avec le lecteur d’Apple")
        absence("l’épisode écouté", "162-continue", continue: true)
        fermerLecteur()

        ouvrir()
        lancer("dernier mer\n", "Le Dernier Méridien, 2026", "le film qui continue") {
            let deja = self.a.buttons["Reprendre"].firstMatch
            return deja.exists ? deja : self.a.buttons["Lecture"].firstMatch
        }
        XCTAssertTrue(parVlc(8), "le film n’est pas lu par VLC")
        absence("le film écouté", "163-continue-vlc", continue: true)
        fermerLecteur()
        reglage(arrierePlan, false)
    }

    // MARK: Le reste

    func test8Pages() {
        ouvrir(verrou: true)
        accueilPret()
        toucher(a.buttons["Réglages"].firstMatch, "réglages")
        photo("50-reglages", apres: 1.5)
        a.swipeUp()
        photo("51-reglages-bas", apres: 1.2)
        retour()
        let soir = a.buttons["Ce soir"].firstMatch
        descendre(vers: soir)
        if toucher(soir, "ce soir") {
            photo("52-ce-soir", apres: 4)
            retour()
        }
        onglet("Direct")
        toucher(bouton("Generales"), "catégorie")
        attendre(2)
        bouton("Une").press(forDuration: 2)
        photo("53-chaine-menu", apres: 0.8)
        if toucher(a.buttons["Programme"].firstMatch, "programme") {
            photo("54-chaine-programme", apres: 3)
            retour()
        }
        toucher(a.buttons["Ajouter à mes chaînes"].firstMatch, "cœur d’une chaîne")
        let aimee = a.buttons["Retirer de mes chaînes"].firstMatch
        if present(aimee, "chaîne aimée") {
            let limite = Date().addingTimeInterval(4)
            while !rouge(aimee), Date() < limite { attendre(0.3) }
            XCTAssertTrue(rouge(aimee), "le cœur touché n’est pas rouge")
        }
        photo("55-chaine-aimee", apres: 0.6)
        if toucher(a.navigationBars.buttons["Mes chaînes"].firstMatch, "mes chaînes") { photo("56-mes-chaines", apres: 2) }
    }

    // MARK: Démonstration

    /// Un glissé lent, comme un vrai pouce.
    private func doux(_ de: Double, _ a: Double, x: Double = 0.4, vitesse: CGFloat = 420) {
        point(x, de).press(forDuration: 0.02, thenDragTo: point(x, a), withVelocity: XCUIGestureVelocity(vitesse), thenHoldForDuration: 0.05)
        attendre(0.7)
    }

    /// Une visite d’une trentaine de secondes, filmée : l’accueil, l’Annuaire, puis la liste en continu.
    func test9Demo() {
        ouvrir()
        accueilPret()
        attendre(4.6)
        doux(0.75, 0.3)
        onglet("Direct")
        attendre(1.4)
        doux(0.8, 0.4)
        toucher(a.buttons["EU"].firstMatch, "pastille EU")
        attendre(0.9)
        toucher(bouton("Belgium"), "Belgique")
        attendre(1.3)
        toucher(a.buttons["France"].firstMatch, "pastille France")
        attendre(0.8)
        toucher(bouton("Generales"), "catégorie")
        attendre(1.6)
        let regle = a.descendants(matching: .any)["regle"].firstMatch
        if regle.waitForExistence(timeout: 5) {
            regle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).press(forDuration: 0.4, thenDragTo: regle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)), withVelocity: 95, thenHoldForDuration: 1.2)
        }
        attendre(1.4)
        doux(0.75, 0.35)
    }
}

/// Des photos prises tout au long d’un geste, qui occupe le robot : on garde les dernières.
private final class Rafale: @unchecked Sendable {
    private let file = DispatchQueue(label: "rafale")
    private var photos: [Data] = []
    private var finie = false

    init() { prendre() }
    private func prendre() {
        file.asyncAfter(deadline: .now() + 0.5) { [self] in
            if finie { return }
            photos = photos.suffix(8) + [XCUIScreen.main.screenshot().pngRepresentation]
            prendre()
        }
    }
    func finir() -> [Data] {
        file.sync {
            finie = true
            return photos
        }
    }
}
