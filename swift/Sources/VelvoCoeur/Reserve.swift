import Foundation

// Le catalogue gardé sur l’iPhone, en petits fichiers lus tous à la fois : deux cent mille titres reviennent en un instant.

private struct Tete: Codable {
    var categories: [Categorie]
    var guides: [String]
    var date: Date
    var manques: [Genre]
    var chaines: Int, films: Int, series: Int
}
private let parFichier = 6000

/// `calcul` pour chaque numéro de 0 à `n` - 1, réparti sur tous les cœurs du processeur.
func surTousLesCoeurs<R: Sendable>(_ n: Int, _ calcul: @Sendable (Int) -> R) -> [R] {
    guard n > 0 else { return [] }
    let sortie = UnsafeMutablePointer<R?>.allocate(capacity: n)
    sortie.initialize(repeating: nil, count: n)
    defer { sortie.deinitialize(count: n); sortie.deallocate() }
    nonisolated(unsafe) let s = sortie
    // Les expressions régulières et les lectures laissent des objets derrière elles : sans ce rangement, la mémoire gonfle.
    DispatchQueue.concurrentPerform(iterations: n) { i in autoreleasepool { s[i] = calcul(i) } }
    return (0..<n).compactMap { s[$0] }
}

private final class FilAPart: TaskExecutor {
    static let partage = FilAPart()
    private let file = DispatchQueue(label: "velvo.calculs", qos: .userInitiated, attributes: .concurrent)
    func enqueue(_ travail: consuming ExecutorJob) {
        let t = UnownedJob(travail)
        file.async { t.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }
}

/// Un long calcul, loin des fils que se partagent les tâches : ni les images ni l’affichage n’attendent après lui.
func aPart<T: Sendable>(_ calcul: @escaping @Sendable () throws -> T) async throws -> T {
    let t = Task.detached(executorPreference: FilAPart.partage) { try calcul() }
    return try await withTaskCancellationHandler { try await t.value } onCancel: { t.cancel() }
}

/// Écrit d’abord à côté, puis remplace : une coupure en plein travail laisse l’ancien catalogue intact.
public func garder(_ c: Catalogue, dans dossier: URL) throws {
    let f = FileManager.default
    let neuf = dossier.deletingLastPathComponent().appending(path: dossier.lastPathComponent + "-neuf", directoryHint: .isDirectory)
    try? f.removeItem(at: neuf)
    try f.createDirectory(at: neuf, withIntermediateDirectories: true)
    func lots(_ n: Int) -> Int { (n + parFichier - 1) / parFichier }
    func ecrire<T: Codable & Sendable>(_ l: [T], _ nom: String) throws {
        let ratees = surTousLesCoeurs(lots(l.count)) { i -> String? in
            do {
                try JSONEncoder().encode(Array(l[(i * parFichier)..<min((i + 1) * parFichier, l.count)])).write(to: neuf.appending(path: "\(nom)-\(i).json"))
                return nil
            } catch { return error.localizedDescription }
        }
        if ratees.contains(where: { $0 != nil }) { throw CocoaError(.fileWriteUnknown) }
    }
    try ecrire(c.chaines, "chaines")
    try ecrire(c.films, "films")
    try ecrire(c.series, "series")
    let tete = Tete(categories: c.categories, guides: c.guides, date: c.date, manques: c.manques, chaines: lots(c.chaines.count), films: lots(c.films.count), series: lots(c.series.count))
    try JSONEncoder().encode(tete).write(to: neuf.appending(path: "tete.json"))
    try? f.removeItem(at: dossier)
    try f.moveItem(at: neuf, to: dossier)
}

/// Le catalogue gardé ; `nil` s’il n’y en a pas, ou s’il est abîmé : il sera redemandé au fournisseur.
public func relire(_ dossier: URL) -> Catalogue? {
    @Sendable func lire<T: Decodable & Sendable>(_ nom: String, _: T.Type) -> T? { (try? Data(contentsOf: dossier.appending(path: nom))).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    func morceaux<T: Codable & Sendable>(_ nom: String, _ n: Int, _: T.Type) -> [T]? {
        let l = surTousLesCoeurs(n) { i in lire("\(nom)-\(i).json", [T].self) ?? [] }
        return l.contains(where: \.isEmpty) ? nil : l.flatMap { $0 }
    }
    guard let t = lire("tete.json", Tete.self), let chaines = morceaux("chaines", t.chaines, Chaine.self), let films = morceaux("films", t.films, Oeuvre.self), let series = morceaux("series", t.series, Oeuvre.self) else { return nil }
    var c = Catalogue()
    (c.chaines, c.films, c.series, c.categories) = (chaines, films, series, t.categories)
    (c.guides, c.date, c.manques) = (t.guides, t.date, t.manques)
    return c
}
