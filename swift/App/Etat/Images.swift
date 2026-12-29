import ImageIO
import SwiftUI
import Synchronization
import UIKit
import VelvoCoeur

/// Une image réduite à sa taille d’affichage, avec ce que ses couleurs permettent.
nonisolated final class ImagePrete: Sendable {
    let image: UIImage
    /// Pour un logo : le fond qui le met en valeur.
    let fond: Fond?
    /// Pour une affiche : sa couleur, assez sombre pour porter du texte blanc.
    let couleur: UIColor?
    struct Fond: Sendable { let haut: UIColor, bas: UIColor }
    init(_ i: UIImage, _ f: Fond?, _ c: UIColor?) { (image, fond, couleur) = (i, f, c) }
}

/// Télécharge, réduit et garde les images : en mémoire pour le défilement, sur l’iPhone pour les prochaines fois.
nonisolated final class Images: Sendable {
    static let partage = Images()

    /// `NSCache` se protège lui-même entre plusieurs fils.
    private nonisolated(unsafe) let memoire: NSCache<NSString, ImagePrete> = {
        let c = NSCache<NSString, ImagePrete>()
        c.totalCostLimit = 180 << 20
        return c
    }()
    private let disque: URLCache = {
        let d = URL.cachesDirectory.appending(path: "images", directoryHint: .isDirectory)
        return URLCache(memoryCapacity: 0, diskCapacity: 700 << 20, directory: d)
    }()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        (c.urlCache, c.timeoutIntervalForRequest, c.httpMaximumConnectionsPerHost) = (nil, 20, 8)
        return URLSession(configuration: c)
    }()

    /// Les adresses qui ne mènent à rien, et jusqu’à quand ne pas y retourner.
    private let absentes = Mutex<[String: Date]>([:])
    func absente(_ u: String) -> Bool { absentes.withLock { ($0[u] ?? .distantPast) > Date() } }
    /// Le site de l’image n’existe plus.
    private static let perdu: Set<URLError.Code> = [.cannotFindHost, .cannotConnectToHost, .unsupportedURL, .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate]
    private func oublier(_ u: String) { absentes.withLock { $0[u] = Date().addingTimeInterval(1800) } }

    private func cle(_ u: String, _ pixels: CGFloat, _ logo: Bool) -> NSString { "\(logo ? "L" : "")\(Int(pixels))|\(u)" as NSString }

    func enMemoire(_ u: String, _ pixels: CGFloat, logo: Bool) -> ImagePrete? { memoire.object(forKey: cle(u, pixels, logo)) }

    /// `pixels` : le plus grand côté voulu.
    @concurrent func charger(_ u: String, _ pixels: CGFloat, logo: Bool) async -> ImagePrete? {
        let k = cle(u, pixels, logo)
        if let i = memoire.object(forKey: k) { return i }
        if absente(u) { return nil }
        guard let url = URL(string: u) ?? u.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap(URL.init) else { return nil }
        let donnees: Data
        if url.isFileURL { donnees = (try? Data(contentsOf: url)) ?? Data() } else {
            let q = URLRequest(url: url)
            if let d = disque.cachedResponse(for: q)?.data { donnees = d } else {
                do {
                    let (d, r) = try await session.data(for: q)
                    let code = (r as? HTTPURLResponse)?.statusCode ?? 0
                    guard code == 200, !d.isEmpty else {
                        // Un serveur débordé aura une autre chance ; une image retirée, non.
                        if code == 200 || (400..<500).contains(code) && code != 408 && code != 429 { oublier(u) }
                        return nil
                    }
                    donnees = d
                } catch {
                    if let e = error as? URLError, Self.perdu.contains(e.code) { oublier(u) }
                    return nil
                }
                // Gardée quoi qu’en dise le serveur : beaucoup de fournisseurs interdisent tout cache par erreur.
                if let garde = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Cache-Control": "max-age=15552000"]) { disque.storeCachedResponse(CachedURLResponse(response: garde, data: donnees), for: q) }
            }
        }
        if Task.isCancelled { return nil }
        guard let cg = reduire(donnees, pixels) else {
            oublier(u)
            return nil
        }
        let points = points(cg)
        let i = ImagePrete(UIImage(cgImage: cg), logo ? fond(points) : nil, logo ? nil : teinte(points).map { UIColor(hue: $0.teinte, saturation: min(0.62, $0.saturation), brightness: 0.3, alpha: 1) })
        memoire.setObject(i, forKey: k, cost: cg.bytesPerRow * cg.height)
        return i
    }

    private func reduire(_ d: Data, _ pixels: CGFloat) -> CGImage? {
        guard let s = CGImageSourceCreateWithData(d as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(s, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: pixels,
        ] as CFDictionary)
    }

    private struct Point { var r = 0.0, g = 0.0, b = 0.0, a = 0.0 }
    private static let cote = 24

    /// L’image en tout petit, pour en lire les couleurs ; vide si c’est impossible.
    private func points(_ cg: CGImage) -> [Point] {
        let n = Self.cote
        var p = [UInt8](repeating: 0, count: n * n * 4)
        let ok = p.withUnsafeMutableBytes { m -> Bool in
            guard let c = CGContext(data: m.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        if !ok { return [] }
        return (0..<(n * n)).map { i in
            let a = Double(p[i * 4 + 3]) / 255
            return a < 0.02 ? Point() : Point(r: Double(p[i * 4]) / 255 / a, g: Double(p[i * 4 + 1]) / 255 / a, b: Double(p[i * 4 + 2]) / 255 / a, a: a)
        }
    }

    /// La teinte qui domine : les points les plus colorés comptent davantage, le blanc et le noir ne disent rien.
    private func teinte(_ l: [Point]) -> (teinte: CGFloat, saturation: CGFloat)? {
        var (r, g, b, poids) = (0.0, 0.0, 0.0, 0.0)
        for q in l where q.a >= 0.3 {
            let ecart = max(q.r, q.g, q.b) - min(q.r, q.g, q.b)
            let w = q.a * (0.02 + ecart * ecart)
            (r, g, b, poids) = (r + q.r * w, g + q.g * w, b + q.b * w, poids + w)
        }
        guard poids > 0 else { return nil }
        var (h, s, e, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(red: r / poids, green: g / poids, blue: b / poids, alpha: 1).getHue(&h, saturation: &s, brightness: &e, alpha: &a)
        return (h, s)
    }

    /// Le fond d’un logo, tiré de ses propres couleurs : sombre derrière un logo clair, clair derrière un logo noir, uni derrière un logo qui a déjà le sien.
    private func fond(_ l: [Point]) -> ImagePrete.Fond? {
        let n = Self.cote
        guard l.count == n * n else { return nil }
        let coins = [l[0], l[n - 1], l[n * (n - 1)], l[n * n - 1]]
        if coins.allSatisfy({ $0.a > 0.95 }) {
            // Une image pleine : on prolonge la couleur de ses bords.
            func bord(_ x: (Point) -> Double) -> Double { coins.map(x).reduce(0, +) / 4 }
            let c = UIColor(red: bord { $0.r }, green: bord { $0.g }, blue: bord { $0.b }, alpha: 1)
            return .init(haut: c, bas: c)
        }
        var (clarte, plein) = (0.0, 0.0)
        for q in l where q.a >= 0.3 {
            clarte += (0.299 * q.r + 0.587 * q.g + 0.114 * q.b) * q.a
            plein += q.a
        }
        guard plein > 0, let t = teinte(l) else { return nil }
        if clarte / plein < 0.2 { return .init(haut: UIColor(white: 0.93, alpha: 1), bas: UIColor(white: 0.8, alpha: 1)) }
        let vive = t.saturation > 0.18, h = vive ? t.teinte : 0.62
        return .init(haut: UIColor(hue: h, saturation: vive ? min(0.72, t.saturation) : 0.12, brightness: vive ? 0.4 : 0.3, alpha: 1), bas: UIColor(hue: h, saturation: vive ? min(0.8, t.saturation) : 0.16, brightness: 0.2, alpha: 1))
    }
}

/// Montre une image du réseau dès qu’elle est là ; déjà vue, elle apparaît tout de suite.
struct ImageReseau<V: View>: View {
    let adresse: String?
    /// Plus grand côté, en points.
    let cote: CGFloat
    var logo = false
    /// Quand il n’y a rien à cette adresse.
    var sinon: (() -> Void)?
    @ViewBuilder let contenu: (ImagePrete?) -> V
    @Environment(\.displayScale) private var echelle
    @State private var prete: (adresse: String, image: ImagePrete)?

    var body: some View {
        let la = adresse.flatMap { a in prete.flatMap { $0.adresse == a ? $0.image : nil } ?? Images.partage.enMemoire(a, cote * echelle, logo: logo) }
        contenu(la)
            .animation(.easeOut(duration: 0.18), value: la == nil)
            .task(id: adresse) {
                guard let adresse, prete?.adresse != adresse else { return }
                // Un serveur débordé a trois chances ; une image qui n’existe pas, une seule.
                for attente in [0, 3, 12] {
                    if attente > 0 { try? await Task.sleep(for: .seconds(attente)) }
                    if Task.isCancelled { return }
                    let i = await Images.partage.charger(adresse, cote * echelle, logo: logo)
                    if Task.isCancelled { return }
                    if let i { return prete = (adresse, i) }
                    if Images.partage.absente(adresse) {
                        sinon?()
                        return
                    }
                }
            }
    }
}

/// Le logo d’une chaîne, posé sur un fond tiré de ses couleurs ; sans logo, son nom.
struct TuileLogo: View {
    let adresse: String?
    let nom: String
    var largeur: CGFloat = 96
    var hauteur: CGFloat = 60
    var rayon: CGFloat = 14
    var sinon: (() -> Void)?

    var body: some View {
        ImageReseau(adresse: adresse, cote: largeur, logo: true, sinon: sinon) { i in
            ZStack {
                if let i {
                    if let f = i.fond { LinearGradient(colors: [Color(f.haut), Color(f.bas)], startPoint: .top, endPoint: .bottom) } else { Teinte.surface }
                    Image(uiImage: i.image).resizable().interpolation(.high).scaledToFit().padding(.horizontal, largeur * 0.1).padding(.vertical, hauteur * 0.12)
                } else {
                    LinearGradient(colors: [Teinte.de(nom), Teinte.de(nom).opacity(0.6)], startPoint: .top, endPoint: .bottom)
                    // Trop petite pour un nom, que l’on lit de toute façon à côté.
                    if hauteur < 64 { Text(initiales).font(.velvo(hauteur * 0.42, .demi)).foregroundStyle(.white.opacity(0.85)) } else {
                        Text(nom).font(.velvo(min(15, hauteur * 0.25), .demi)).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7).padding(4)
                    }
                }
            }
        }
        .frame(width: largeur, height: hauteur).clipShape(.rect(cornerRadius: rayon)).accessibilityHidden(true)
    }

    /// « Canal Sport » : « CS ».
    private var initiales: String { nom.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased() }
}

/// Ce qui fait reconnaître une catégorie : le logo d’une de ses chaînes, ou trois affiches d’un seul tenant. Une image introuvable laisse sa place à la suivante.
struct ImageCategorie: View {
    let genre: Genre
    let images: [String]
    let nom: String
    let largeur: CGFloat, hauteur: CGFloat
    var rayon: CGFloat = 13
    @State private var perdues: Set<String> = []

    var body: some View {
        let l = images.map { genre == .direct ? $0 : aLaTaille($0, .vignette) }.filter { !perdues.contains($0) && !Images.partage.absente($0) }
        if genre == .direct || l.isEmpty {
            TuileLogo(adresse: l.first, nom: nom, largeur: largeur, hauteur: hauteur, rayon: rayon) { if let u = l.first { perdues.insert(u) } }
        } else {
            HStack(spacing: 2) {
                ForEach(l.prefix(3), id: \.self) { u in
                    ImageReseau(adresse: u, cote: hauteur * 1.5, sinon: { perdues.insert(u) }) { i in
                        Teinte.surface.overlay { if let i { Image(uiImage: i.image).resizable().scaledToFill() } }.clipped()
                    }
                }
            }
            .frame(width: largeur, height: hauteur).clipShape(.rect(cornerRadius: rayon)).accessibilityHidden(true)
        }
    }
}

/// Une affiche de film ou de série ; sans image, son titre sur une couleur qui lui est propre.
struct Affiche: View {
    let adresse: String?
    let titre: String
    let largeur: CGFloat
    var rayon: CGFloat = 12
    var taille: Taille = .affiche

    var body: some View {
        ImageReseau(adresse: adresse.map { aLaTaille($0, taille) }, cote: largeur * 1.5) { i in
            Rectangle().fill(LinearGradient(colors: [Teinte.de(titre), Teinte.de(titre).opacity(0.55)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    if let i { Image(uiImage: i.image).resizable().scaledToFill() }
                    else if largeur >= 70 { Text(titre).font(.velvo(max(13, largeur * 0.12), .demi)).multilineTextAlignment(.center).minimumScaleFactor(0.7).padding(largeur < 110 ? 5 : 8) }
                }
        }
        .frame(width: largeur, height: largeur * 1.5).clipShape(.rect(cornerRadius: rayon)).accessibilityHidden(true)
    }
}

/// Une grande image qui remplit sa place.
struct Fond: View {
    let adresse: String?
    var taille: Taille = .fond
    var cote: CGFloat = 900
    var body: some View {
        ImageReseau(adresse: adresse.map { aLaTaille($0, taille) }, cote: cote) { i in
            Color.clear.overlay { if let i { Image(uiImage: i.image).resizable().scaledToFill().transition(.opacity) } }.clipped()
        }
        .accessibilityHidden(true)
    }
}
