import NaturalLanguage
@preconcurrency import Translation
import SwiftUI

/// Beaucoup de fournisseurs n’ont les descriptions qu’en anglais. L’iPhone les traduit lui-même : rien n’en sort.
@Observable final class Traductions {
    /// Texte du fournisseur, et sa traduction.
    private(set) var faites: [String: String] = [:]
    /// Les langues que l’iPhone sait traduire, mais qu’il doit d’abord télécharger.
    private(set) var aTelecharger: Set<String> = []

    /// Un iPhone simulé ne sait pas traduire : le robot des essais donne la traduction.
    static let essai: String? = {
        #if DEBUG
        return ProcessInfo.processInfo.environment["VELVO_TRADUCTION"]
        #else
        return nil
        #endif
    }()
    @ObservationIgnored private var essaiRecu = false

    nonisolated static let francais = Locale.Language(identifier: "fr")

    /// `nil` : déjà en français, ou trop court pour en être sûr.
    static func langue(de t: String) -> String? {
        let r = NLLanguageRecognizer()
        r.processString(t)
        guard let (l, sur) = r.languageHypotheses(withMaximum: 1).first, sur > 0.7, l != .french, l != .undetermined else { return nil }
        return l.rawValue
    }

    /// Traduit tout de suite si l’iPhone a déjà cette langue. Sinon, on proposera de la télécharger.
    func lire(_ t: String, de l: String) async {
        if faites[t] != nil { return }
        if let e = Self.essai {
            if essaiRecu { faites[t] = e } else { aTelecharger.insert(l) }
            return
        }
        switch await Self.etat(l) {
        case .installed: if let r = try? await Self.traduire(t, de: l) { recevoir(t, de: l, r) }
        case .supported: aTelecharger.insert(l)
        default: break
        }
    }

    func recevoir(_ t: String, de l: String, _ traduit: String) {
        essaiRecu = true
        withAnimation(.easeOut(duration: 0.2)) {
            faites[t] = traduit
            aTelecharger.remove(l)
        }
    }

    private nonisolated static func etat(_ l: String) async -> LanguageAvailability.Status {
        await LanguageAvailability().status(from: Locale.Language(identifier: l), to: francais)
    }
    private nonisolated static func traduire(_ t: String, de l: String) async throws -> String {
        try await TranslationSession(installedSource: Locale.Language(identifier: l), target: francais).translate(t).targetText
    }
}

/// Ce que raconte un film, une série ou un épisode, en français dès que l’iPhone le peut. Toucher le texte le montre en entier.
struct Recit: View {
    let texte: String
    var taille: CGFloat = 17
    var interligne: CGFloat = 4
    var lignes = 5
    @Environment(Modele.self) private var modele
    @State private var toutLire = false
    @State private var langue: String?
    @State private var demande: TranslationSession.Configuration?

    var body: some View {
        let t = modele.traductions, traduit = t.faites[texte]
        VStack(alignment: .leading, spacing: 2) {
            Text(traduit ?? texte).font(.velvo(taille)).lineSpacing(interligne).foregroundStyle(.white.opacity(0.9)).lineLimit(toutLire ? nil : lignes)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                .onTapGesture { withAnimation(.snappy) { toutLire.toggle() } }
                .accessibilityHint(toutLire ? "" : "Toucher pour tout lire")
            if traduit == nil, let langue, t.aTelecharger.contains(langue) {
                Button { traduire(langue) } label: { Label("Traduire en français", systemImage: "character.bubble").font(.velvo(15, .demi)).frame(minHeight: 44).contentShape(.rect) }.buttonStyle(Appui())
            }
        }
        .task(id: texte) {
            langue = Traductions.langue(de: texte)
            if let langue { await t.lire(texte, de: langue) }
        }
        // La première fois, iOS demande s’il peut télécharger la langue. Ensuite, tout se traduit de soi-même.
        .translationTask(demande) { s in
            if let langue, let r = try? await s.translate(texte) { t.recevoir(texte, de: langue, r.targetText) }
            demande = nil
        }
    }

    private func traduire(_ l: String) {
        if let e = Traductions.essai { return modele.traductions.recevoir(texte, de: l, e) }
        demande = TranslationSession.Configuration(source: Locale.Language(identifier: l), target: Traductions.francais)
    }
}
