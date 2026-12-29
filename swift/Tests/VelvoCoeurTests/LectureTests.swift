import Foundation
import Testing
@testable import VelvoCoeur

private let xtream = Source(id: "x", nom: "Maison", acces: .xtream(serveur: "http://exemple.tv:8080", utilisateur: "moi", motDePasse: "secret"), hls: true)
private let liste = Source(id: "m", nom: "Liste", acces: .m3u(lien: "http://exemple.tv/liste.m3u", guide: nil))
private func chaine(_ n: Int, _ e: Etiquettes = Etiquettes()) -> Version { Version("x", AccesFlux(flux: "\(n)"), e) }
private func deLaListe(_ n: Int) -> Version { Version("m", AccesFlux(adresse: "http://exemple.tv/moi/secret/\(n)"), Etiquettes()) }
private func essayer(_ v: Version) -> [Essai] { essais(.direct, [v], [xtream, liste]) }
private func moteurs(_ v: Version, _ h: HabitudesHls, _ date: Date = Date()) -> [Moteur] { h.ranger(essayer(v), date: date).map(\.moteur) }
/// Le HLS n’a rien donné, VLC a montré l’image.
private func rater(_ h: inout HabitudesHls, _ v: Version, sansImage: Bool = false) {
    let l = essayer(v)
    h.retenir(l[1], apres: [Echec(l[0], sansImage: sansImage)])
}

@Test func uneChaineQueSeulVlcOuvreCommenceParLuiUneSemaine() {
    var h = HabitudesHls()
    #expect(moteurs(chaine(1), h) == [.apple, .vlc])
    rater(&h, chaine(1))
    #expect(moteurs(chaine(1), h) == [.vlc, .apple])
    #expect(moteurs(chaine(2), h) == [.apple, .vlc])
    #expect(moteurs(chaine(1), h, Date().addingTimeInterval(8 * 86_400)) == [.apple, .vlc])
}

@Test(arguments: [true, false]) func deuxChainesRateesAccusentLeFournisseur(codes: Bool) {
    func v(_ n: Int) -> Version { codes ? chaine(n) : deLaListe(n) }
    var h = HabitudesHls()
    rater(&h, v(1))
    rater(&h, v(1)) // la même deux fois n’en fait pas deux
    #expect(moteurs(v(3), h) == [.apple, .vlc])
    rater(&h, v(2))
    #expect(moteurs(v(3), h) == [.vlc, .apple])
    #expect(moteurs(codes ? deLaListe(3) : chaine(3), h) == [.apple, .vlc])
    #expect(moteurs(v(3), h, Date().addingTimeInterval(8 * 86_400)) == [.apple, .vlc])
}

/// Du son sans image, ou une chaîne annoncée en 4K ou en H.265 : c’est son format, le HLS du fournisseur marche.
@Test func unFormatInconnuNAccuseQueLaChaine() {
    var quatreK = Etiquettes(), hevc = Etiquettes()
    (quatreK.qualite, hevc.hevc) = (.uhd, true)
    var h = HabitudesHls()
    for n in 1...3 { rater(&h, chaine(n), sansImage: true) }
    for n in 4...6 { rater(&h, chaine(n, quatreK)) }
    for n in 7...9 { rater(&h, chaine(n, hevc)) }
    #expect(moteurs(chaine(1), h) == [.vlc, .apple])
    #expect(moteurs(chaine(4, quatreK), h) == [.vlc, .apple])
    #expect(moteurs(chaine(10), h) == [.apple, .vlc])
}

/// La première chaîne en 4K perd quelques secondes à passer d’un lecteur à l’autre ; pas les suivantes.
@Test func uneChaineEn4KPrepareLesAutres() {
    var quatreK = Etiquettes()
    quatreK.qualite = .uhd
    func v(_ n: Int, _ source: String = "x") -> Version { Version(source, AccesFlux(flux: "\(n)"), quatreK) }
    var h = HabitudesHls()
    #expect(moteurs(v(1), h) == [.apple, .vlc])
    rater(&h, v(1), sansImage: true)
    #expect(moteurs(v(2), h) == [.vlc, .apple])
    #expect(moteurs(chaine(3), h) == [.apple, .vlc], "les chaînes ordinaires n’y sont pour rien")
    #expect(moteurs(v(2), h, Date().addingTimeInterval(8 * 86_400)) == [.apple, .vlc])
    // Le lecteur de l’iPhone, choisi pour l’une d’elles, le reste pour elle seule.
    let l = essayer(v(2))
    h.retenir(l[0], apres: [Echec(l[1], voulu: true)])
    #expect(moteurs(v(2), h) == [.apple, .vlc])
    #expect(moteurs(v(4), h) == [.vlc, .apple])
    // VLC choisi à la main ne dit rien des autres.
    var aLaMain = HabitudesHls()
    let m = essayer(v(5))
    aLaMain.retenir(m[1], apres: [Echec(m[0], sansImage: true, voulu: true)])
    #expect(moteurs(v(5), aLaMain) == [.vlc, .apple])
    #expect(moteurs(v(6), aLaMain) == [.apple, .vlc])
}

@Test func leHlsQuiMarcheDisculpeLeFournisseur() {
    var h = HabitudesHls()
    rater(&h, chaine(1))
    h.retenir(essayer(chaine(2))[0], apres: [])
    rater(&h, chaine(3))
    #expect(moteurs(chaine(4), h) == [.apple, .vlc])
    #expect(moteurs(chaine(3), h) == [.vlc, .apple])
    // Et la chaîne qui se remet à marcher en HLS y revient.
    h.retenir(essayer(chaine(3))[0], apres: [])
    #expect(moteurs(chaine(3), h) == [.apple, .vlc])
}

@Test func unLecteurChoisiALaMainLeReste() {
    var h = HabitudesHls()
    let l = essayer(chaine(1)), plusTard = Date().addingTimeInterval(400 * 86_400)
    h.retenir(l[1], apres: [Echec(l[0], sansImage: true, voulu: true)])
    rater(&h, chaine(2)) // une autre chaîne ne le fait pas oublier
    #expect(moteurs(chaine(1), h, plusTard) == [.vlc, .apple])
    #expect(moteurs(chaine(3), h) == [.apple, .vlc])
    h.retenir(l[0], apres: [Echec(l[1], sansImage: true, voulu: true)])
    #expect(moteurs(chaine(1), h) == [.apple, .vlc])
}

@Test func uneAutreVersionNeProuveRienContreLeHls() {
    // La 4K est en panne partout ; la HD, elle, a démarré du premier coup avec VLC.
    let quatreK = essayer(chaine(1)).map { Echec($0) }, hd = essayer(chaine(2))
    var h = HabitudesHls()
    h.retenir(hd[1], apres: quatreK)
    #expect(moteurs(chaine(1), h) == [.apple, .vlc])
    #expect(moteurs(chaine(2), h) == [.apple, .vlc])
}

/// Ce que l’on garde sur l’iPhone ne contient ni l’adresse ni les codes d’une liste.
@Test func lesHabitudesNeRetiennentAucunCode() throws {
    var h = HabitudesHls()
    rater(&h, deLaListe(1))
    let texte = String(decoding: try JSONEncoder().encode(h), as: UTF8.self)
    #expect(!texte.contains("secret"))
    #expect(!texte.contains("exemple"))
    let relues = try JSONDecoder().decode(HabitudesHls.self, from: Data(texte.utf8))
    #expect(relues == h)
}
