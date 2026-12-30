import Foundation
import Testing
@testable import VelvoCoeur

@MainActor private final class FauxLien: LienTele {
    var ordres: [String] = []
    var refuse: Set<String> = []
    func connecter(_ id: String) async throws { ordres.append("connecter \(id)") }
    func quitter() { ordres.append("quitter") }
    func charger(_ v: VideoTele) async throws {
        ordres.append("charger \(v.essai.adresse) à \(Int(v.depart))")
        if refuse.contains(v.essai.adresse) { throw URLError(.badServerResponse) }
    }
    func lire() { ordres.append("lire") }
    func pause() { ordres.append("pause") }
    func aller(_ s: Double) { ordres.append("aller \(Int(s))") }
    func volume(_ v: Double) { ordres.append("volume \(v)") }
    func pistes(_ ids: [String]) { ordres.append("pistes \(ids.joined(separator: ","))") }
    func vitesse(_ v: Double) async throws { throw URLError(.unsupportedURL) }
}

@MainActor private final class Salon {
    let lien = FauxLien()
    var t = Date(timeIntervalSince1970: 1_800_000_000)
    var notes: [String] = []
    var langues = Langues(), choisies: [String: Langues] = [:]
    lazy var tele = Tele(.init(
        lien: lien,
        essais: { m in ["a", "b"].map { EssaiTele(adresse: "\(m.cle)/\($0)", type: "video/mp4") } },
        noter: { [unowned self] m, p, _ in notes.append("\(m.cle)@\(Int(p))") },
        suivant: { m in m.cle == "serie:x:1:1" ? Media(cle: "serie:x:1:2", genre: .episode, titre: "x", repere: Repere(genre: .episode, id: "x", titre: "x", saison: 1, numero: 2)) : nil },
        retrouver: { cle in Media(cle: cle, genre: .film, titre: "retrouvé") },
        langues: { [unowned self] in langues },
        choisies: { [unowned self] m in choisies[m.cleOeuvre] ?? Langues() },
        retenir: { [unowned self] m, l in choisies[m.cleOeuvre] = l },
        maintenant: { [unowned self] in t },
        dormir: { _ in try await Task.sleep(for: .seconds(3600)) }))
    func laisser() async { for _ in 0..<20 { await Task.yield() } }
}

private let film = Media(cle: "film:f", genre: .film, titre: "f", depart: 90)
private let salonTv = Appareil(id: "1", nom: "Salon")

@MainActor @Test func leFilmPartSurLaTeleLaOuOnEnEtait() async {
    let s = Salon()
    s.tele.connecter(salonTv, film)
    await s.laisser()
    #expect(s.tele.connexion == .enCours && s.lien.ordres == ["connecter 1"])
    s.tele.signaler(.connecte(salonTv, volume: 0.4))
    await s.laisser()
    #expect(s.tele.connexion == .faite && s.lien.ordres.last == "charger film:f/a à 90")
    s.tele.signaler(.joue)
    s.t += 10
    s.tele.signaler(.temps(position: 100, duree: 6000))
    #expect(s.tele.position == 100 && s.tele.joue && s.notes.last == "film:f@100")
    let m = s.tele.quitter()
    #expect(m?.depart == 100 && s.tele.connexion == .aucune && s.lien.ordres.last == "quitter")
}

@MainActor @Test func uneVersionRefuseeLaissePasserLaSuivantePuisLaPanne() async {
    let s = Salon()
    s.lien.refuse = ["film:f/a"]
    s.tele.signaler(.connecte(salonTv, volume: 1))
    s.tele.envoyer(film)
    await s.laisser()
    #expect(s.lien.ordres == ["charger film:f/a à 90", "charger film:f/b à 90"])
    s.tele.signaler(.erreur) // écho de la version précédente
    #expect(s.tele.phase == .chargement)
    s.t += 3
    s.tele.signaler(.erreur)
    #expect(s.tele.phase == .panne && s.tele.panne?.definitive == false)
}

@MainActor @Test func apresUnSautLAnciennePositionEstIgnoree() async {
    let s = Salon()
    s.tele.signaler(.connecte(salonTv, volume: 1))
    s.tele.envoyer(film)
    s.tele.signaler(.joue)
    s.t += 9
    s.tele.signaler(.temps(position: 95, duree: 6000))
    s.tele.aller(3000)
    s.t += 1
    s.tele.signaler(.temps(position: 97, duree: 6000))
    #expect(s.tele.position == 3000)
    s.tele.signaler(.temps(position: 3001, duree: 6000))
    #expect(s.tele.position == 3001)
}

@MainActor @Test func lEpisodeSuivantSEnchaineSeulementSiLaTeleEtaitVivante() async {
    let s = Salon()
    let e = Media(cle: "serie:x:1:1", genre: .episode, titre: "x", repere: Repere(genre: .episode, id: "x", titre: "x", saison: 1, numero: 1))
    s.tele.signaler(.connecte(salonTv, volume: 1))
    s.tele.envoyer(e)
    s.tele.choisirVitesse(1.5)
    s.tele.signaler(.temps(position: 0, duree: 1200))
    s.tele.signaler(.fin)
    await s.laisser()
    #expect(s.tele.media?.cle == "serie:x:1:2")
    s.tele.envoyer(e)
    s.tele.signaler(.temps(position: 0, duree: 1200))
    s.t += 60
    s.tele.signaler(.fin)
    #expect(s.tele.media?.cle == "serie:x:1:1" && s.tele.phase == .fin)
}

@MainActor @Test func enRouvrantLAppliOnRetrouveCeQuePasseLaTele() async {
    let s = Salon()
    s.tele.signaler(.connecte(salonTv, volume: 1))
    s.tele.signaler(.media(cle: "film:z"))
    await s.laisser()
    #expect(s.tele.media?.titre == "retrouvé")
    s.tele.signaler(.deconnecte)
    #expect(s.tele.media == nil && s.tele.connexion == .aucune && s.tele.echec == nil)
}

@MainActor @Test func uneTeleMuetteEstDite() async {
    let s = Salon()
    s.tele.connecter(salonTv, film)
    s.tele.signaler(.deconnecte)
    #expect(s.tele.echec == "Salon ne répond pas" && s.tele.connexion == .aucune)
}

@MainActor @Test func laLangueVoulueSeMetAussiSurLaTele() async {
    let s = Salon()
    s.langues = Langues(audio: "fr", textes: .siBesoin)
    s.tele.signaler(.connecte(salonTv, volume: 1))
    s.tele.envoyer(film)
    await s.laisser()
    func pistes(_ mise: String) -> SignalTele { .pistes(audio: [Piste(id: "1", nom: "Anglais", langue: "en", active: mise == "1"), Piste(id: "2", nom: "Français", langue: "fr", active: mise == "2")], sousTitres: [Piste(id: "7", nom: "Français", langue: "fr", active: false)]) }
    s.tele.signaler(pistes("1"))
    s.tele.signaler(pistes("1"))
    #expect(s.lien.ordres.dropFirst() == ["pistes 2"])
    // À la main, l’anglais ; les sous-titres suivent, et le choix est gardé pour ce film.
    s.tele.signaler(pistes("2"))
    s.tele.choisirAudio("1")
    #expect(s.lien.ordres.last == "pistes 1,7")
    #expect(s.choisies["film:f"]?.audio == "en")
}
