import Testing
@testable import VelvoCoeur

@Test(arguments: [
    ("fre", "", "Français"), ("fr-CA", "French", "Français"), ("fre", "VFF Atmos", "Français, VFF Atmos"), ("qaa", "", "Version originale"),
    ("fre", "VFQ", "Français, VFQ"), ("fre", "FRE", "Français"), ("eng", "SDH", "Anglais, SDH"),
    ("", "", "Piste 3"), ("und", "Commentaires", "Commentaires"),
])
func unePisteSeNommeParSaLangue(code: String, nom: String, attendu: String) { #expect(nomLangue(code, nom, 3) == attendu) }

@Test func laLangueDeLIPhoneEstProposeeDOffice() {
    #expect(langueProposee(["fr-FR", "en-US"]) == "fr")
    #expect(langueProposee(["br-FR", "nl_BE"]) == "nl")
    #expect(langueProposee([]) == nil)
    #expect(languesProposees.first?.nom == "Français")
    #expect(Set(languesProposees.map(\.code)).count == languesProposees.count)
}

/// Quand le même film existe en plusieurs versions, celle de la langue voulue passe devant. En français, c’est déjà fait.
@Test func laVersionDansLaLangueVouluePasseDevant() {
    func v(_ flux: String, _ pays: String?, _ langue: Langue? = nil) -> Version {
        var e = Etiquettes()
        (e.pays, e.langue) = (pays, langue)
        return Version("s", AccesFlux(flux: flux), e)
    }
    let l = [v("vf", "FR", .vf), v("multi", nil, .multi), v("arabe", "AR"), v("egypte", "EG"), v("vost", "US", .vost)]
    #expect(l.parlant("ar")?.flux == "arabe")
    // Aucune en anglais : celle en plusieurs langues le contient sans doute.
    #expect(l.parlant("en")?.flux == "multi")
    #expect(l.parlant("fr") == nil && l.parlant(nil) == nil)
    #expect([v("vf", "FR", .vf), v("vost", nil, .vost)].parlant("ar") == nil)
    #expect([v("arabe", "AR"), v("egypte", "EG")].parlant("ar") == nil)
}

@Test func unCodeSEcritDePlusieursFacons() {
    #expect(dansLaLangue("fra", "fr") && dansLaLangue("fr-CA", "fre") && dansLaLangue("vie", "vie"))
    #expect(!dansLaLangue("eng", "fr") && !dansLaLangue("", "fr") && !dansLaLangue("vie", "tha"))
}
