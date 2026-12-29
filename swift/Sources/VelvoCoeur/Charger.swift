import Foundation

/// Ce que l’appli est en train de lire.
public enum Avancee: Sendable, Equatable { case chaines, films, series, liste, rangement }

private let formeListe = Motif(#"^\x{feff}?\s*(?:#EXT|#PLAYLIST|[a-z]+://)"#, sansCasse: true)
/// Reconnaît une liste M3U à ses premiers caractères.
private func estListe(_ debut: Data) -> Bool { formeListe.correspond(enTexte(debut)) }

/// Essaie les accès saisis. Rend l’accès à garder : un lien M3U de fournisseur devient un accès Xtream.
public func verifier(_ acces: Acces, reseau: Reseau = Reseau()) async throws -> (acces: Acces, compte: Compte?) {
    if let client = ClientXtream(acces, reseau: reseau) { return (acces, try await client.connecter()) }
    guard case let .m3u(lien, _) = acces else { return (acces, nil) }
    if let x = xtreamDepuisLien(lien), let client = ClientXtream(x, reseau: reseau) {
        do { return (x, try await client.connecter()) }
        catch let e as ErreurSource where e == .identifiants || e == .expire { throw e }
        catch let e as CancellationError { throw e }
        catch {}
    }
    let debut = try await reseau.debut(lien)
    // Une liste compressée se reconnaît à ses deux premiers octets.
    guard debut.starts(with: [0x1F, 0x8B]) || estListe(debut) else { throw ErreurSource.illisible }
    return (acces, nil)
}

private func lireListe(_ url: URL) throws -> Brut {
    let texte = try decompresser(url)
    defer { if texte != url { try? FileManager.default.removeItem(at: texte) } }
    let d = try Data(contentsOf: texte, options: .alwaysMapped)
    guard estListe(d.prefix(400)) else { throw ErreurSource.illisible }
    var lecteur = LecteurM3U()
    var i = d.startIndex
    while i < d.endIndex {
        // Ligne par ligne, sans jamais transformer toute la liste en texte.
        let fin = d[i...].firstIndex { $0 == 0x0A || $0 == 0x0D } ?? d.endIndex
        if fin > i { lecteur.ligne(enTexte(d[i..<fin])) }
        if lecteur.lues % 2000 == 0 { try Task.checkCancellation() }
        i = fin < d.endIndex ? d.index(after: fin) : fin
    }
    return lecteur.terminer()
}

/// `dossier` : là où sont rangées les listes importées.
public func chargerSource(_ source: Source, reseau: Reseau = Reseau(), dossier: URL = .documentsDirectory, avancer: @escaping @Sendable (Avancee) -> Void = { _ in }) async throws -> Catalogue {
    var brut: Brut
    var guide: String?
    switch source.acces {
    case .xtream:
        guard let client = ClientXtream(source.acces, reseau: reseau) else { throw ErreurSource.vide }
        brut = try await client.telecharger { avancer($0 == .direct ? .chaines : $0 == .films ? .films : .series) }
    case let .m3u(lien, g):
        avancer(.liste)
        let recu = try await reseau.fichier(lien, delai: 120)
        defer { try? FileManager.default.removeItem(at: recu) }
        brut = try await aPart { try lireListe(recu) }
        guide = g
    case let .fichier(garde, _, g):
        avancer(.liste)
        let u = dossier.appending(path: garde)
        guard FileManager.default.fileExists(atPath: u.path(percentEncoded: false)) else { throw ErreurSource.fichier }
        do { brut = try await aPart { try lireListe(u) } } catch ErreurSource.illisible { throw ErreurSource.fichier }
        guide = g
    }
    if let guide, !brut.guides.contains(guide) { brut.guides.insert(guide, at: 0) }
    if brut.vide { throw ErreurSource.vide }
    avancer(.rangement)
    let pret = brut
    return try await aPart { try construireCatalogue(pret, source: source.id) }
}
