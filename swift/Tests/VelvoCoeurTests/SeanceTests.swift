import Foundation
import Testing
@testable import VelvoCoeur

@MainActor private final class FauxLecteur: Pilote {
    var ordres: [String] = []
    func charger(_ e: Essai, depart: Double) { ordres.append("charger \(e.adresse) à \(Int(depart))") }
    func lire() { ordres.append("lire") }
    func pause() { ordres.append("pause") }
    func aller(_ s: Double) { ordres.append("aller \(Int(s))") }
    func audio(_ id: String) { ordres.append("audio \(id)") }
    func sousTitre(_ id: String?) { ordres.append("texte \(id ?? "aucun")") }
    func muet(_ oui: Bool) {}
    func vitesse(_ v: Double) {}
    func image(_ max: CGSize?) {}
    func vider() { ordres.append("vider") }
    var charges: [String] { ordres.filter { $0.hasPrefix("charger") } }
}

@MainActor private final class Banc {
    let apple = FauxLecteur(), vlc = FauxLecteur()
    var t = Date(timeIntervalSince1970: 1_000_000)
    var notes: [Double] = []
    var montres: [String] = []
    var langues = Langues(), choisies: [String: Langues] = [:]
    var code = 404
    /// Le temps passe tout seul : la surveillance se déclenche.
    var defile = false
    var seance: Seance!

    init() {
        seance = Seance(.init(
            pilote: { [self] in $0 == .apple ? apple : vlc },
            essais: { m in ["a", "b"].map { Essai(adresse: "\(m.cle)-\($0)", moteur: $0 == "a" ? .apple : .vlc, hls: false) } },
            sonder: { [self] _ in code },
            noter: { [self] _, p, _ in notes.append(p) },
            montrer: { [self] _, e, echecs in montres.append(([e.adresse] + echecs.map { $0.essai.adresse + ($0.sansImage ? " sans image" : $0.lent ? " trop lent" : " en panne") }).joined(separator: ", ")) },
            langues: { [self] in langues },
            choisies: { [self] in choisies[$0.cleOeuvre] ?? Langues() },
            retenir: { [self] in choisies[$0.cleOeuvre] = $1 },
            maintenant: { [self] in t },
            // Les relances sont immédiates ; la surveillance d’une seconde, elle, ne se déclenche pas.
            dormir: { [self] s in
                guard s == 1 else { return }
                if !defile { return try await Task.sleep(for: .seconds(60)) }
                t += 1
                await Task.yield()
            }
        ))
    }
    func temps(_ p: Double, duree: Double = 6000) {
        t += 1
        seance.signaler(.temps(position: p, charge: p, duree: duree))
    }
    func laisser() async { for _ in 0..<30 { await Task.yield() } }
}

@MainActor @Test func uneVideoIllisiblePasseAuLecteurSuivantPuisExpliqueLaPanne() async {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "film:x", genre: .film, titre: "X", depart: 120))
    #expect(b.apple.charges == ["charger film:x-a à 120"])
    b.seance.signaler(.erreur)
    await b.laisser()
    #expect(b.vlc.charges == ["charger film:x-b à 120"])
    #expect(b.apple.ordres.last == "vider")
    b.seance.signaler(.erreur)
    await b.laisser()
    #expect(b.seance.phase == .panne)
    #expect(b.seance.panne?.titre == "Ce film n’est plus sur le serveur")
}

@MainActor @Test func uneImageQuiTientDitCeQuiNAvaitRienDonne() async {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "direct:1", genre: .direct, titre: "Une"))
    b.seance.signaler(.erreur)
    await b.laisser()
    for p in 1...4 { b.temps(Double(p)) }
    #expect(b.montres.isEmpty)
    for p in 5...20 { b.temps(Double(p)) }
    #expect(b.montres == ["direct:1-b, direct:1-a en panne"])
}

/// Trop d’attente : le lecteur suivant s’en charge. Le premier n’est en cause que si l’autre, lui, est parti vite.
@MainActor @Test(arguments: [2.0, 12]) func uneVideoQuiTardeNAccuseLeLecteurQueSiLAutreEstRapide(attente: Double) async {
    let b = Banc()
    b.defile = true
    b.seance.ouvrir(Media(cle: "direct:1", genre: .direct, titre: "Une"))
    let ouverte = b.t
    while b.vlc.charges.isEmpty { await Task.yield() }
    b.defile = false
    #expect((15...18).contains(b.t.timeIntervalSince(ouverte)))
    b.t += attente
    for p in 1...10 { b.temps(Double(p)) }
    #expect(b.montres == [attente < 8 ? "direct:1-b, direct:1-a trop lent" : "direct:1-b"])
}

@MainActor @Test func leSonSansImagePasseAuLecteurSuivantDepuisLeDebut() async {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "film:x", genre: .film, titre: "X", depart: 120))
    b.temps(121)
    b.temps(122)
    b.seance.signaler(.sansImage)
    #expect(b.vlc.charges == ["charger film:x-b à 120"])
    #expect(b.apple.ordres.last == "vider")
    for p in 121...130 { b.temps(Double(p)) }
    #expect(b.montres == ["film:x-b, film:x-a sans image"])
}

@MainActor @Test func uneRadioNAPasDImageEtSEcoute() async {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "direct:9", genre: .direct, titre: "Radio"))
    b.temps(1)
    b.seance.signaler(.sansImage)
    b.seance.signaler(.pret)
    b.temps(1)
    b.temps(2)
    b.seance.signaler(.sansImage)
    await b.laisser()
    #expect(b.vlc.charges.count == 1)
    #expect(b.seance.phase == .lecture)
    #expect(b.seance.joue)
}

@MainActor @Test func unFluxQuiMarchaitEstRelanceAuMemeEndroit() async {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "film:x", genre: .film, titre: "X"))
    b.seance.signaler(.pret)
    for p in 1...40 { b.temps(Double(p)) }
    b.seance.signaler(.erreur)
    b.seance.signaler(.erreur) // un second signal de la même panne ne compte pas
    await b.laisser()
    #expect(b.apple.charges.last == "charger film:x-a à 40")
    #expect(b.vlc.charges.isEmpty)
    #expect(!b.notes.isEmpty)
}

@MainActor @Test func unDirectNAPasDeFinEtNeSeDeplacePas() async {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "direct:1", genre: .direct, titre: "Une"))
    b.temps(50)
    b.seance.aller(10)
    #expect(!b.apple.ordres.contains("aller 10"))
    b.seance.signaler(.fin)
    await b.laisser()
    #expect(b.apple.charges.count == 2)
    #expect(b.seance.phase == .chargement)
}

@MainActor @Test func apresUnSautLAnciennePositionEstIgnoree() {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "film:x", genre: .film, titre: "X"))
    b.temps(100)
    b.seance.aller(3000)
    b.temps(101)
    #expect(b.seance.position == 3000)
    b.temps(3001)
    #expect(b.seance.position == 3001)
}

// MARK: Langues

private func voix(_ codes: String..., active: Int = 1) -> [Piste] { codes.enumerated().map { i, c in Piste(id: "\(i + 1)", nom: nomLangue(c, "", i + 1), langue: c, active: i + 1 == active) } }
private func textes(_ noms: (String, String)..., active: Int = 0) -> [Piste] { noms.enumerated().map { i, n in Piste(id: "\(i + 1)", nom: nomLangue(n.0, n.1, i + 1), langue: n.0, active: i + 1 == active) } }
private let filmX = Media(cle: "film:x", genre: .film, titre: "X"), filmY = Media(cle: "film:y", genre: .film, titre: "Y")

@MainActor @Test func laLangueVoulueSeMetSurToutesLesVideos() {
    let b = Banc()
    b.langues = Langues(audio: "fr", textes: .siBesoin)
    b.seance.ouvrir(filmX)
    b.seance.signaler(.pistes(audio: voix("eng", "fre"), sousTitres: []))
    #expect(b.apple.ordres.last == "audio 2")
    // Déjà en français, ou sans français du tout : rien à changer.
    for pistes in [voix("fr-FR", "en"), voix("eng", "ger")] {
        b.seance.ouvrir(filmY)
        b.seance.signaler(.pistes(audio: pistes, sousTitres: []))
        #expect(b.apple.ordres.last == "charger film:y-a à 0")
    }
}

@MainActor @Test func lesPistesArriventUneAUneEtRienNEstDemandeDeuxFois() {
    let b = Banc()
    b.langues = Langues(audio: "fr", textes: .siBesoin)
    b.seance.ouvrir(filmX)
    b.seance.signaler(.pistes(audio: voix("eng"), sousTitres: []))
    b.seance.signaler(.pistes(audio: voix("eng", "fre"), sousTitres: []))
    // Le lecteur n’a pas encore obéi, et la voix à venir se passe de sous-titres.
    for _ in 0..<3 { b.seance.signaler(.pistes(audio: voix("eng", "fre"), sousTitres: textes(("fre", "")))) }
    #expect(b.apple.ordres.dropFirst() == ["audio 2"])
}

/// La voix, les sous-titres, celui qui est déjà mis ; et ce qui est demandé.
@MainActor @Test(arguments: [
    (["eng"], [("fre", ""), ("eng", "")], 0, "texte 1"),
    (["eng"], [("fre", "Forced"), ("fre", "SDH"), ("fre", "Complets")], 0, "texte 3"),
    (["eng"], [("fre", "Forced"), ("fre", "SDH")], 1, "texte 2"),
    (["eng"], [("ger", "")], 0, nil),
    (["fre"], [("fre", ""), ("eng", "")], 0, nil),
    (["fre"], [("fre", ""), ("eng", "")], 1, "texte aucun"),
    (["fre"], [("fre", "Forcés"), ("eng", "")], 1, nil),
    (["und"], [("fre", "")], 0, nil),
    (["qaa"], [("fre", "")], 0, "texte 1"),
] as [([String], [(String, String)], Int, String?)])
func desSousTitresSeulementSiBesoin(parlees: [String], ecrits: [(String, String)], mis: Int, demande: String?) {
    let b = Banc()
    b.langues = Langues(audio: "fr", textes: .siBesoin)
    b.seance.ouvrir(filmX)
    let audio = parlees.enumerated().map { i, c in Piste(id: "\(i + 1)", nom: nomLangue(c, "", i + 1), langue: c, active: i == 0) }
    let l = ecrits.enumerated().map { i, n in Piste(id: "\(i + 1)", nom: nomLangue(n.0, n.1, i + 1), langue: n.0, active: i + 1 == mis) }
    b.seance.signaler(.pistes(audio: audio, sousTitres: l))
    #expect(b.apple.ordres.dropFirst().last == demande)
}

@MainActor @Test func lesSousTitresVoulusOuRefusesPartout() {
    let b = Banc()
    b.langues = Langues(audio: nil, textes: .langue("ar"))
    b.seance.ouvrir(filmX)
    b.seance.signaler(.pistes(audio: voix("eng", "ara"), sousTitres: textes(("eng", ""), ("ara", ""), active: 1)))
    #expect(b.apple.ordres.dropFirst() == ["texte 2"])
    b.langues.textes = .sans
    b.seance.ouvrir(filmY)
    b.seance.signaler(.pistes(audio: voix("eng"), sousTitres: textes(("eng", ""), active: 1)))
    #expect(b.apple.ordres.last == "texte aucun")
    // La voix que propose la vidéo, et des sous-titres dans la langue de l’iPhone quand ce n’est pas la sienne.
    b.langues = Langues(audio: nil, textes: .siBesoin, lue: "fr")
    b.seance.ouvrir(filmX)
    b.seance.signaler(.pistes(audio: voix("eng", "fre"), sousTitres: textes(("eng", ""), ("fre", ""))))
    #expect(b.apple.ordres.last == "texte 2")
}

@MainActor @Test func unChoixALaMainNeVautQuePourCeFilm() {
    let b = Banc()
    b.langues = Langues(audio: "fr", textes: .siBesoin)
    b.seance.ouvrir(filmX)
    b.seance.signaler(.pistes(audio: voix("fre", "eng"), sousTitres: textes(("fre", ""))))
    b.seance.choisirAudio("2")
    // En anglais, le français s’écrit ; et rien ne revient en arrière quand le lecteur a obéi.
    #expect(b.apple.ordres.dropFirst() == ["audio 2", "texte 1"])
    b.seance.signaler(.pistes(audio: voix("fre", "eng", active: 2), sousTitres: textes(("fre", ""), active: 1)))
    b.seance.choisirSousTitre(nil)
    b.seance.signaler(.pistes(audio: voix("fre", "eng", active: 2), sousTitres: textes(("fre", ""))))
    #expect(b.apple.ordres.last == "texte aucun")
    // Le film d’après suit de nouveau ce que l’on veut partout.
    b.seance.ouvrir(filmY)
    b.seance.signaler(.pistes(audio: voix("eng", "fre"), sousTitres: textes(("fre", ""))))
    #expect(b.apple.ordres.last == "audio 2")
    // Et celui-ci retrouve ses choix.
    b.seance.ouvrir(filmX)
    b.seance.signaler(.pistes(audio: voix("fre", "eng"), sousTitres: textes(("fre", ""), active: 1)))
    #expect(b.apple.ordres.suffix(2) == ["audio 2", "texte aucun"])
}

@MainActor @Test func unChoixSuitTouteLaSerieJusquAuNomDeLaPiste() {
    let b = Banc()
    b.langues = Langues(audio: "fr", textes: .siBesoin)
    func episode(_ n: Int) -> Media { Media(cle: "serie:s:1:\(n)", genre: .episode, titre: "S", repere: Repere(genre: .episode, id: "s", titre: "S", saison: 1, numero: n)) }
    func pistes(_ mise: Int) -> [Piste] { [("fre", "VFF"), ("fre", "Audiodescription"), ("eng", "")].enumerated().map { i, n in Piste(id: "\(i + 1)", nom: nomLangue(n.0, n.1, i + 1), langue: n.0, active: i + 1 == mise) } }
    b.seance.ouvrir(episode(1))
    b.seance.signaler(.pistes(audio: pistes(3), sousTitres: []))
    #expect(b.apple.ordres.last == "audio 1", "une voix ordinaire passe avant l’audiodescription")
    b.seance.choisirAudio("2")
    b.seance.ouvrir(episode(2))
    b.seance.signaler(.pistes(audio: pistes(1), sousTitres: []))
    #expect(b.apple.ordres.last == "audio 2")
    // Cet épisode ne l’a pas : la même langue fait l’affaire.
    b.seance.ouvrir(episode(3))
    b.seance.signaler(.pistes(audio: voix("eng", "fre"), sousTitres: []))
    #expect(b.apple.ordres.last == "audio 2")
}

@MainActor @Test func changerLaLangueVouluePrendEffetToutDeSuite() {
    let b = Banc()
    b.langues = Langues(audio: "fr", textes: .siBesoin)
    b.seance.ouvrir(filmX)
    b.seance.signaler(.pistes(audio: voix("fre", "eng"), sousTitres: []))
    b.langues.audio = "en"
    b.seance.revoirLangues()
    #expect(b.apple.ordres.last == "audio 2")
}

@MainActor @Test func laVitesseSuitLaSerieMaisPasLeFilmSuivant() {
    let b = Banc()
    func episode(_ n: Int) -> Media { Media(cle: "serie:s:1:\(n)", genre: .episode, titre: "S", repere: Repere(genre: .episode, id: "s", titre: "S", saison: 1, numero: n)) }
    b.seance.ouvrir(episode(1))
    b.seance.choisirVitesse(1.5)
    b.seance.ouvrir(episode(2))
    #expect(b.seance.vitesse == 1.5)
    b.seance.ouvrir(Media(cle: "film:x", genre: .film, titre: "X"))
    #expect(b.seance.vitesse == 1)
}

@MainActor @Test(arguments: [true, false]) func unAppelMetEnPauseEtLeFilmRepartSiLIphoneLePropose(propose: Bool) {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "film:x", genre: .film, titre: "X"))
    b.temps(100)
    b.seance.interrompre()
    #expect(!b.seance.joue)
    #expect(b.apple.ordres.last == "pause")
    b.seance.finInterruption(reprendre: propose)
    #expect(b.seance.joue == propose)
    #expect(b.apple.ordres.last == (propose ? "lire" : "pause"))
}

@MainActor @Test func unDirectCoupeParUnAppelReprendLaOuEnEstLaChaine() {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "direct:1", genre: .direct, titre: "Une"))
    b.temps(50)
    b.seance.interrompre()
    b.seance.finInterruption(reprendre: true)
    #expect(b.apple.charges.count == 2)
    #expect(b.seance.joue)
}

@MainActor @Test func unePauseVoulueLeResteApresUnAppel() {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "film:x", genre: .film, titre: "X"))
    b.temps(100)
    b.seance.basculer()
    b.seance.interrompre()
    b.seance.finInterruption(reprendre: true)
    #expect(!b.seance.joue)
}

@MainActor @Test func enPauseRienNeRepartToutSeul() async {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "film:x", genre: .film, titre: "X"))
    for p in 1...40 { b.temps(Double(p)) }
    b.seance.basculer()
    b.seance.signaler(.erreur)
    await b.laisser()
    #expect(b.apple.charges.count == 1)
    #expect(!b.seance.joue)
    b.seance.basculer()
    #expect(b.apple.charges.count == 2)
    #expect(b.apple.charges.last == "charger film:x-a à 40")
}

/// Un seul écran par abonnement : le serveur met quelques secondes à oublier la chaîne que l’on quitte.
@MainActor @Test func unRefusADroitAUnSecondTourEtUnSeul() async {
    let b = Banc()
    b.code = 403
    b.seance.ouvrir(Media(cle: "direct:1", genre: .direct, titre: "Une"))
    for attendue in [Phase.chargement, .panne] {
        b.seance.signaler(.erreur)
        await b.laisser()
        b.seance.signaler(.erreur)
        await b.laisser()
        #expect(b.apple.charges.count == 2)
        #expect(b.seance.phase == attendue)
    }
    #expect(b.seance.panne?.titre == "Le serveur refuse la lecture")
}

@MainActor @Test func changerDeLecteurGardeLaPlaceEtSeRetient() {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "film:x", genre: .film, titre: "X"))
    for p in 1...40 { b.temps(Double(p)) }
    #expect(b.seance.lecteurs == [.apple, .vlc])
    b.seance.choisirLecteur(.vlc)
    #expect(b.apple.ordres.last == "vider")
    #expect(b.vlc.charges == ["charger film:x-b à 40"])
    for p in 41...50 { b.temps(Double(p)) }
    #expect(b.montres.last == "film:x-b, film:x-a sans image")
}

/// Une pause courte reprend où elle était ; une longue mène là où en est la chaîne.
@MainActor @Test(arguments: [10.0, 90]) func unDirectNAttendPasLongtemps(pause: Double) {
    let b = Banc()
    b.seance.ouvrir(Media(cle: "direct:1", genre: .direct, titre: "Une"))
    b.temps(1)
    b.seance.basculer()
    b.t += pause
    b.seance.basculer()
    #expect(b.seance.joue)
    #expect(b.apple.ordres.last == (pause > 30 ? "charger direct:1-a à 0" : "lire"))
}
