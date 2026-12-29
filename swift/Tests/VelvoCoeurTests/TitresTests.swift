import Foundation
import Testing
@testable import VelvoCoeur

private struct Lu: Decodable {
    var titre: String?, nom: String?, annee: Int?, qualite: String?, langue: String?, pays: String?, hdr: Bool?, hevc: Bool?, cle: String, separateur: Bool?, adulte: Bool?
}
private struct Cas: Decodable { var brut: String, plat: String, titre: Lu, chaine: Lu, categorie: Lu }

private func dire(_ nom: String, _ annee: Int?, _ e: Etiquettes, _ cle: String, _ plus: Bool?) -> String {
    "\(nom) | \(annee ?? 0) | \(e.qualite?.rawValue ?? "") \(e.langue?.rawValue ?? "") \(e.pays ?? "") \(e.hdr) \(e.hevc) | \(cle) | \(plus ?? false)"
}
private func dire(_ l: Lu, _ plus: Bool?) -> String {
    "\(l.titre ?? l.nom ?? "") | \(l.annee ?? 0) | \(l.qualite ?? "") \(l.langue ?? "") \(l.pays ?? "") \(l.hdr ?? false) \(l.hevc ?? false) | \(l.cle) | \(plus ?? false)"
}

@Test func titresChainesEtCategoriesCommeLaReference() throws {
    let cas = try reference("titres", [Cas].self)
    var ecarts: [String] = []
    func verifier(_ quoi: String, _ brut: String, _ obtenu: String, _ voulu: String) {
        if obtenu != voulu { ecarts.append("\(quoi) « \(brut) »\n   obtenu \(obtenu)\n   voulu  \(voulu)") }
    }
    for c in cas {
        verifier("plat", c.brut, plat(c.brut), c.plat)
        let t = lireTitre(c.brut)
        verifier("titre", c.brut, dire(t.titre, t.annee, t.etiquettes, t.cle, nil), dire(c.titre, nil))
        let h = lireNomChaine(c.brut)
        verifier("chaîne", c.brut, dire(h.nom, nil, h.etiquettes, h.cle, h.separateur), dire(c.chaine, c.chaine.separateur))
        let k = lireNomCategorie(c.brut)
        verifier("catégorie", c.brut, dire(k.nom, nil, k.etiquettes, k.cle, k.adulte), dire(c.categorie, c.categorie.adulte))
    }
    comparer(ecarts, sur: cas.count, "noms")
}

@Test func unGrandCatalogueSeLitVite() {
    let debut = Date()
    for i in 0..<20_000 { _ = lireTitre("|FR| Le Film Numéro \(i) (2024) 4K VOSTFR") }
    print("MESURE 20 000 titres : \(Date().timeIntervalSince(debut)) s")
}

@Test func uneCategoriePourAdultesSeReconnaitDansChaqueLangue() {
    for n in ["XX | FOR ADULT", "ADULT +18 PORN", "+18 | ADULTS", "FR | ADULTES", "ES | ADULTOS", "IT | ADULTI", "DE | ERWACHSENE", "NL | VOLWASSENEN", "TR | YETİŞKİN", "XXX", "VOD EROTIK", "18+ VOD"] {
        #expect(lireNomCategorie(n).adulte, "\(n)")
    }
    for n in ["US | ADULT SWIM", "FR | JEUNES ADULTES", "YOUNG ADULT", "EU | FRANCE CINEMA", "VIP | UEFA PPV 18", "KO | KOREA"] {
        #expect(!lireNomCategorie(n).adulte, "\(n)")
    }
}
