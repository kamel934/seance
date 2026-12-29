import SwiftUI
import UniformTypeIdentifiers
import VelvoCoeur

/// Le premier écran : un rideau de velours, le V, et un seul geste, coller le message du fournisseur.
struct Connexion: View {
    @Environment(Modele.self) private var modele
    @Environment(\.displayScale) private var echelle
    /// Le rideau est ouvert : l’appli prend la place.
    var fini: () -> Void

    private enum Etape { case accueil, reconnus, connexion, prete }
    @State private var etape = Etape.accueil
    @State private var acces: Acces?
    @State private var source: Source?
    @State private var message: String?
    @State private var saisie: Saisie?
    @State private var ouvert = false
    @State private var arrivee = false

    struct Saisie: Identifiable { let id = UUID(); var acces: Acces?; var erreur: String? }

    var body: some View {
        ZStack {
            Rideau(ouvert: ouvert, eclat: etape != .accueil)
            VStack(spacing: 0) {
                Spacer(minLength: 60)
                GrandV(taille: 168)
                Text("Velvo").font(.velvo(46, .gras)).tracking(-1.4).padding(.top, 26).opacity(arrivee ? 1 : 0)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 40)
                // Le formulaire est translucide : le panneau s’efface derrière lui.
                panneau.padding(.horizontal, 14).offset(y: arrivee ? 0 : 60).opacity(arrivee && saisie == nil ? 1 : 0).animation(.easeOut(duration: 0.2), value: saisie == nil)
            }
            .padding(.bottom, 10)
            .opacity(ouvert ? 0 : 1).scaleEffect(ouvert ? 1.12 : 1)
        }
        // Dès qu’il s’écarte, les touches vont à l’appli.
        .allowsHitTesting(!ouvert)
        .onAppear { withAnimation(.smooth(duration: 0.9).delay(0.75)) { arrivee = true } }
        .sheet(item: $saisie) { s in
            FormulaireSource(depart: s.acces, erreur: s.erreur) { a in
                saisie = nil
                connecter(a)
            }
        }
        .sensoryFeedback(.success, trigger: etape == .prete) { _, oui in oui }
    }

    @ViewBuilder private var panneau: some View {
        VStack(spacing: 16) {
            if etape == .accueil {
                Text("Copie le message de ton fournisseur, puis colle-le ici.").font(.velvo(18, .moyen)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                BoutonColler { recevoir($0) }.frame(height: 56)
                if let message { Text(message).font(.velvo(15)).foregroundStyle(Teinte.rougeTexte).multilineTextAlignment(.center) }
                Button("Saisir mes codes moi-même") { saisie = Saisie() }.font(.velvo(17, .demi)).frame(minHeight: 44)
                Label("Les codes restent dans cet iPhone.", systemImage: "lock.fill").font(.velvo(14)).foregroundStyle(.white.opacity(0.78))
            } else {
                ForEach(Array(lignes.enumerated()), id: \.offset) { i, l in Ligne(nom: l.nom, valeur: l.valeur, etat: l.etat, retard: Double(i) * 0.14) }
            }
        }
        .padding(22).frame(maxWidth: .infinity)
        .glassEffect(.regular.tint(.black.opacity(0.32)), in: .rect(cornerRadius: 34))
        .animation(.smooth(duration: 0.45), value: etape)
    }

    private var lignes: [(nom: String, valeur: String, etat: Ligne.Etat)] {
        let compte: Ligne.Etat = source != nil ? .fait : etape == .connexion ? .attente : .vide
        let avancee = source.flatMap { modele.suivi[$0.id]?.avancee }
        let arrive = switch avancee {
        case .chaines: "Les chaînes arrivent"
        case .films: "Les films arrivent"
        case .series: "Les séries arrivent"
        case .liste: "La liste arrive"
        case .rangement: "Rangement par catégorie"
        case nil: "Chaînes, films et séries"
        }
        let contenu = etape == .prete ? "Tout est prêt" : arrive
        var l: [(String, String, Ligne.Etat)] = []
        switch acces {
        case let .xtream(serveur, _, _): l = [("Serveur", URL(string: serveur)?.host() ?? serveur, compte), ("Identifiants", "Reconnus", compte)]
        case let .m3u(lien, _): l = [("Liste M3U", URL(string: lien)?.host() ?? "Lien reconnu", compte)]
        default: l = [("Fichier", "Reconnu", compte)]
        }
        return l + [("Catalogue", contenu, etape == .prete ? .fait : source != nil ? .attente : .vide)]
    }

    private func recevoir(_ texte: String) {
        guard let a = lireMessage(texte) else {
            message = "Je ne trouve pas de codes dans ce que tu as copié."
            return
        }
        connecter(a)
    }

    private func connecter(_ a: Acces) {
        (message, acces, etape) = (nil, a, .reconnus)
        Task {
            try? await Task.sleep(for: .seconds(0.9))
            etape = .connexion
            do {
                let s = try await modele.ajouter(a)
                source = s
                await modele.actualiser(s).value
                // L’accès est bon, mais rien n’est arrivé : on le dit ici plutôt que d’ouvrir une appli vide.
                if let e = modele.suivi[s.id]?.erreur {
                    modele.retirer(s.id)
                    source = nil
                    return corriger(a, e)
                }
                etape = .prete
                try? await Task.sleep(for: .seconds(0.55))
                await attendreLAffiche()
                withAnimation(.easeIn(duration: 0.4)) { ouvert = true }
                try? await Task.sleep(for: .seconds(Rideau.ouverture + 0.1))
                fini()
            } catch { corriger(a, error.localizedDescription) }
        }
    }

    /// Rouvre le formulaire avec ce qui a été saisi, et ce qui ne va pas.
    private func corriger(_ a: Acces, _ erreur: String) {
        etape = .accueil
        saisie = Saisie(acces: a, erreur: erreur)
    }

    /// L’accueil se prépare derrière le rideau : on lui laisse le temps de poser sa grande affiche, sans l’attendre trop longtemps.
    private func attendreLAffiche() async {
        guard let a = modele.vitrine.une.first?.oeuvre.affiche else { return }
        let u = aLaTaille(a, .fond), limite = Date().addingTimeInterval(2.5)
        while Date() < limite, !Images.partage.absente(u), Images.partage.enMemoire(u, Vedette.cote * echelle, logo: false) == nil { try? await Task.sleep(for: .milliseconds(60)) }
    }
}

private struct Ligne: View {
    enum Etat { case vide, attente, fait }
    let nom: String, valeur: String, etat: Etat, retard: Double
    @State private var la = false

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                if etat == .attente { ProgressView().tint(.white) }
                Image(systemName: "circle").opacity(etat == .vide ? 0.4 : 0)
                Image(systemName: "checkmark.circle.fill").opacity(etat == .fait ? 1 : 0).scaleEffect(etat == .fait ? 1 : 0.4)
            }
            .font(.system(size: 24)).foregroundStyle(.white).frame(width: 28, height: 28).animation(.snappy, value: etat).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(nom).font(.velvo(14)).foregroundStyle(.white.opacity(0.78))
                Text(valeur).font(.velvo(18, .demi)).lineLimit(1).truncationMode(.middle).contentTransition(.opacity)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 46).opacity(la ? 1 : 0).offset(y: la ? 0 : 14)
        .onAppear { withAnimation(.smooth(duration: 0.5).delay(retard)) { la = true } }
        .accessibilityElement(children: .combine).accessibilityValue(etat == .fait ? "Fait" : etat == .attente ? "En cours" : "")
    }
}

/// Le bouton « Coller » d’Apple : il lit le presse-papiers sans demander d’autorisation.
struct BoutonColler: UIViewRepresentable {
    var recevoir: (String) -> Void

    final class Cible: UIResponder {
        var recevoir: (String) -> Void
        init(_ r: @escaping (String) -> Void) {
            recevoir = r
            super.init()
            pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.plainText.identifier, UTType.url.identifier])
        }
        override func paste(itemProviders: [NSItemProvider]) {
            guard let p = itemProviders.first(where: { $0.canLoadObject(ofClass: NSString.self) }) else { return }
            _ = p.loadObject(ofClass: String.self) { t, _ in
                if let t { Task { @MainActor in self.recevoir(t) } }
            }
        }
    }

    func makeCoordinator() -> Cible { Cible(recevoir) }
    func makeUIView(context: Context) -> UIPasteControl {
        let c = UIPasteControl.Configuration()
        (c.baseBackgroundColor, c.baseForegroundColor, c.cornerStyle, c.displayMode) = (.white, UIColor(Teinte.encre), .capsule, .iconAndLabel)
        let b = UIPasteControl(configuration: c)
        b.target = context.coordinator
        b.accessibilityIdentifier = "coller"
        return b
    }
    func updateUIView(_ v: UIPasteControl, context: Context) { context.coordinator.recevoir = recevoir }
}

/// Codes Xtream, lien M3U ou fichier, à la main.
struct FormulaireSource: View {
    enum Forme: String, CaseIterable { case xtream = "Codes Xtream", m3u = "Lien M3U", fichier = "Fichier" }
    @Environment(\.dismiss) private var fermer
    @State private var forme = Forme.xtream
    @State private var serveur = ""
    @State private var utilisateur = ""
    @State private var motDePasse = ""
    @State private var lien = ""
    @State private var guide = ""
    @State private var clair = false
    @State private var choix = false
    @State private var erreur: String?
    /// Longueur du mot de passe envoyé. Le champ est vidé, mais garde ses points : encore plein en partant, iOS proposerait de l’enregistrer, même refusé.
    @State private var parti = 0
    var envoyer: (Acces) -> Void

    init(depart: Acces? = nil, erreur: String? = nil, envoyer: @escaping (Acces) -> Void) {
        self.envoyer = envoyer
        _erreur = State(initialValue: erreur)
        switch depart {
        case let .xtream(s, u, p): (_serveur, _utilisateur, _motDePasse) = (State(initialValue: s), State(initialValue: u), State(initialValue: p))
        case let .m3u(l, g): (_forme, _lien, _guide) = (State(initialValue: .m3u), State(initialValue: l), State(initialValue: g ?? ""))
        case .fichier: _forme = State(initialValue: .fichier)
        case nil: break
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let erreur { Section { Text(erreur).foregroundStyle(Teinte.rougeTexte).accessibilityIdentifier("erreur") } }
                Section { Picker("Type", selection: $forme) { ForEach(Forme.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }
                switch forme {
                case .xtream:
                    Section {
                        champ("Serveur", $serveur, "http://exemple.tv:8080", .URL)
                        champ("Identifiant", $utilisateur, "Obligatoire")
                        HStack {
                            LabeledContent("Mot de passe") {
                                Group { if clair { TextField("Obligatoire", text: $motDePasse) } else { SecureField(parti > 0 ? String(repeating: "•", count: parti) : "Obligatoire", text: $motDePasse).textContentType(.oneTimeCode) } }
                                    .multilineTextAlignment(.trailing).textInputAutocapitalization(.never).autocorrectionDisabled()
                            }
                            Button(clair ? "Cacher" : "Afficher", systemImage: clair ? "eye.slash" : "eye") { clair.toggle() }.labelStyle(.iconOnly).buttonStyle(.plain).frame(width: 40, height: 40)
                        }
                    } footer: { Text("Les codes restent dans cet iPhone.") }
                case .m3u:
                    Section {
                        champ("Lien", $lien, "http://exemple.tv/liste.m3u", .URL)
                        champ("Guide TV", $guide, "Facultatif", .URL)
                    } footer: { Text("Le lien reste dans cet iPhone.") }
                case .fichier:
                    Button("Choisir un fichier .m3u", systemImage: "folder") { choix = true }.frame(minHeight: 44)
                }
            }
            .font(.velvo(17)).listSectionSpacing(18).contentMargins(.top, 10, for: .scrollContent)
            .navigationTitle("Mes codes").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer", systemImage: "xmark") { fermer() } }
                if forme != .fichier { ToolbarItem(placement: .confirmationAction) { Button { valider() } label: { Text("Se connecter").font(.velvo(17, .demi)).foregroundStyle(pret ? Teinte.encre : .white.opacity(0.4)) }.buttonStyle(.glassProminent).tint(pret ? .white : .white.opacity(0.12)).disabled(!pret) } }
            }
            .fileImporter(isPresented: $choix, allowedContentTypes: [.m3uPlaylist, .plainText, .data]) { r in
                guard let u = try? r.get() else { return }
                importer(u)
            }
        }
        .presentationDetents([.medium, .large]).preferredColorScheme(.dark)
    }

    private var pret: Bool {
        func rempli(_ s: String) -> Bool { !s.trimmingCharacters(in: .whitespaces).isEmpty }
        if parti > 0 { return true }
        return forme == .xtream ? rempli(serveur) && rempli(utilisateur) && rempli(motDePasse) : rempli(lien)
    }

    private func champ(_ nom: String, _ t: Binding<String>, _ aide: String, _ clavier: UIKeyboardType = .default) -> some View {
        LabeledContent(nom) { TextField(aide, text: t).multilineTextAlignment(.trailing).keyboardType(clavier).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityLabel(nom) }
    }

    private func valider() {
        func net(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if parti > 0 { return }
        if forme == .m3u { return envoyer(.m3u(lien: net(lien), guide: net(guide).isEmpty ? nil : net(guide))) }
        guard let s = nettoyerServeur(serveur) else { return erreur = ErreurSource.injoignable.localizedDescription }
        let a = Acces.xtream(serveur: s, utilisateur: net(utilisateur), motDePasse: net(motDePasse))
        (parti, motDePasse) = (motDePasse.count, "")
        envoyer(a)
    }

    private func importer(_ u: URL) {
        let ouvert = u.startAccessingSecurityScopedResource()
        defer { if ouvert { u.stopAccessingSecurityScopedResource() } }
        let copie = URL.documentsDirectory.appending(path: "liste-\(UUID().uuidString.prefix(8)).m3u")
        do {
            try FileManager.default.copyItem(at: u, to: copie)
            envoyer(.fichier(garde: copie.lastPathComponent, nom: u.lastPathComponent, guide: nil))
        } catch { erreur = "Ce fichier n’a pas pu être lu." }
    }
}
extension UTType { static let m3uPlaylist = UTType(filenameExtension: "m3u") ?? .plainText }
