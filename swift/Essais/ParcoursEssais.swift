import XCTest

/// Parcourt l’appli comme le ferait quelqu’un, avec le faux fournisseur, et photographie chaque écran.
@MainActor final class ParcoursEssais: XCTestCase {
    private var a: XCUIApplication!
    private var serveur: String { ProcessInfo.processInfo.environment["VELVO_SERVEUR"] ?? "http://127.0.0.1:8123" }

    override func setUp() async throws { continueAfterFailure = true }

    // MARK: Outils

    private func ouvrir(remise: Bool = false) {
        a = XCUIApplication()
        a.launchArguments = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        if remise { a.launchEnvironment["VELVO_REMISE"] = "1" }
        a.launch()
    }
    nonisolated private static func ranger(_ d: Data, _ nom: String) {
        guard let dossier = ProcessInfo.processInfo.environment["VELVO_PHOTOS"] else { return }
        try? d.write(to: URL(fileURLWithPath: dossier).appendingPathComponent(nom + ".png"))
    }
    private func photo(_ nom: String, apres s: Double = 1.2) {
        attendre(s)
        Self.ranger(XCUIScreen.main.screenshot().pngRepresentation, nom)
    }
    private func attendre(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
    private func bouton(_ texte: String) -> XCUIElement { a.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", texte)).firstMatch }
    @discardableResult private func toucher(_ e: XCUIElement, _ quoi: String, _ delai: Double = 8, ligne: UInt = #line) -> Bool {
        guard e.waitForExistence(timeout: delai) else {
            XCTFail("introuvable : \(quoi)", line: ligne)
            Self.ranger(XCUIScreen.main.screenshot().pngRepresentation, "echec-\(ligne)")
            Self.ranger(Data(a.debugDescription.utf8), "echec-\(ligne)-arbre")
            return false
        }
        if e.isHittable { e.tap() } else { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        return true
    }
    private func onglet(_ nom: String) { toucher(a.tabBars.buttons[nom].firstMatch, "onglet \(nom)", 20) }
    private func point(_ x: Double, _ y: Double) -> XCUICoordinate { a.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
    private func accueilPret(ligne: UInt = #line) { XCTAssertTrue(a.tabBars.buttons["Direct"].firstMatch.waitForExistence(timeout: 60), "l’accueil n’arrive pas", line: ligne) }

    // MARK: Connexion

    func test1MauvaisCodes() {
        ouvrir(remise: true)
        photo("01-connexion", apres: 3)
        toucher(a.buttons["Saisir mes codes moi-même"], "saisie")
        remplir("faux")
        photo("02-codes", apres: 0.6)
        toucher(a.buttons["Se connecter"], "se connecter")
        XCTAssertTrue(a.staticTexts["erreur"].waitForExistence(timeout: 20), "aucune erreur affichée")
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
        toucher(bouton("Generales FHD"), "catégorie")
        photo("15-chaines", apres: 3)
        // Le pouce sur le bord : la photo se prend pendant le geste.
        let regle = a.descendants(matching: .any)["regle"].firstMatch
        if regle.waitForExistence(timeout: 5) {
            DispatchQueue.global().asyncAfter(deadline: .now() + 2.6) { Self.ranger(XCUIScreen.main.screenshot().pngRepresentation, "16-chaines-pouce") }
            regle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).press(forDuration: 0.3, thenDragTo: regle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)), withVelocity: 160, thenHoldForDuration: 2.5)
        } else { XCTFail("règle introuvable") }
        photo("17-chaines-apres-saut", apres: 2)
    }

    func test5Lecteur() {
        ouvrir()
        onglet("Direct")
        toucher(bouton("Generales FHD"), "catégorie", 20)
        attendre(2)
        toucher(bouton("Une"), "chaîne")
        photo("20-lecteur", apres: 5)
        let video = a.descendants(matching: .any)["video"].firstMatch
        attendre(3)
        photo("21-lecteur-seul", apres: 0.5)
        if video.waitForExistence(timeout: 5) { video.tap() }
        photo("22-lecteur-commandes", apres: 0.8)
        if toucher(a.buttons["Chaînes"].firstMatch, "liste des chaînes") {
            photo("23-lecteur-chaines", apres: 2)
            point(0.85, 0.5).tap()
            attendre(0.8)
        }
        if !a.buttons["Réglages de la vidéo"].exists { video.tap() }
        if toucher(a.buttons["Réglages de la vidéo"].firstMatch, "réglages de la vidéo") {
            photo("24-lecteur-reglages", apres: 1.2)
            point(0.2, 0.5).tap()
            attendre(0.6)
        }
        if !a.buttons["Sur la télé"].exists { video.tap() }
        if toucher(a.buttons["Sur la télé"].firstMatch, "sur la télé") {
            photo("25-sur-la-tele", apres: 1.5)
            toucher(a.navigationBars.buttons["Fermer"].firstMatch, "fermer la feuille")
            attendre(0.8)
        }
        point(0.5, 0.7).press(forDuration: 0.05, thenDragTo: point(0.5, 0.2))
        photo("26-lecteur-chaine-suivante", apres: 4)
        if !a.buttons["Fermer"].exists { video.tap() }
        toucher(a.buttons["Fermer"].firstMatch, "fermer")
        photo("27-retour-debout", apres: 2)
        XCTAssertLessThan(a.frame.width, a.frame.height, "l’appli reste couchée après le lecteur")
    }

    // MARK: Films et séries

    func test6Films() {
        ouvrir()
        onglet("Films")
        photo("30-films", apres: 3)
        toucher(bouton("Nouveautes 2026"), "catégorie de films")
        photo("31-films-liste", apres: 3)
        toucher(bouton("Rue des Lampions"), "un film", 5)
        photo("32-film-simple", apres: 3)
        a.navigationBars.buttons.firstMatch.tap()
        attendre(1)
        onglet("Recherche")
        let champ = a.searchFields.firstMatch
        if toucher(champ, "champ de recherche") {
            photo("33-recherche-vide", apres: 1)
            champ.typeText("mar")
            photo("34-recherche", apres: 2.5)
            if toucher(bouton("Les Marées"), "Les Marées") {
                photo("35-serie", apres: 4)
                a.swipeUp()
                photo("36-serie-episodes", apres: 2)
                a.swipeUp()
                photo("37-serie-bas", apres: 2)
            }
        }
    }

    func test7Film() {
        ouvrir()
        onglet("Recherche")
        let champ = a.searchFields.firstMatch
        guard toucher(champ, "champ de recherche", 20) else { return }
        champ.typeText("dernier mer\n")
        guard toucher(bouton("Le Dernier Méridien"), "Le Dernier Méridien") else { return }
        photo("40-film", apres: 4)
        if toucher(a.buttons["Télécharger"].firstMatch, "télécharger") { photo("41-film-telecharge", apres: 2) }
        a.swipeUp()
        photo("42-film-bas", apres: 2)
        a.swipeDown()
        attendre(1)
        toucher(a.buttons["Lecture"].firstMatch, "lecture")
        photo("43-film-lecture", apres: 5)
        attendre(3.5)
        point(0.85, 0.5).doubleTap()
        photo("44-film-saut", apres: 0.15)
        attendre(2)
        let video = a.descendants(matching: .any)["video"].firstMatch
        if !a.buttons["Fermer"].exists { video.tap() }
        photo("45-film-commandes", apres: 0.8)
        if !a.buttons["Fermer"].exists { video.tap() }
        toucher(a.buttons["Fermer"].firstMatch, "fermer")
        photo("46-film-reprendre", apres: 2)
        onglet("Accueil")
        photo("47-accueil-reprendre", apres: 3)
    }

    // MARK: Le reste

    func test8Pages() {
        ouvrir()
        accueilPret()
        toucher(a.buttons["Réglages"].firstMatch, "réglages")
        photo("50-reglages", apres: 1.5)
        a.swipeUp()
        photo("51-reglages-bas", apres: 1.2)
        a.navigationBars.buttons.firstMatch.tap()
        attendre(1)
        for _ in 0..<6 where !a.buttons["Ce soir"].exists { a.swipeUp(velocity: .slow) }
        if toucher(a.buttons["Ce soir"].firstMatch, "ce soir") {
            photo("52-ce-soir", apres: 4)
            a.navigationBars.buttons.firstMatch.tap()
        }
        onglet("Direct")
        toucher(bouton("Generales FHD"), "catégorie")
        attendre(2)
        bouton("Une").press(forDuration: 1.2)
        photo("53-chaine-menu", apres: 0.8)
        if toucher(a.buttons["Programme"].firstMatch, "programme") { photo("54-chaine-programme", apres: 3) }
    }
}
