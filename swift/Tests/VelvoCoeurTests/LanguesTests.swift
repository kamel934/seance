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

@Test func unCodeSEcritDePlusieursFacons() {
    #expect(dansLaLangue("fra", "fr") && dansLaLangue("fr-CA", "fre") && dansLaLangue("vie", "vie"))
    #expect(!dansLaLangue("eng", "fr") && !dansLaLangue("", "fr") && !dansLaLangue("vie", "tha"))
}
