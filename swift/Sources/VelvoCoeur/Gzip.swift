import Foundation
import zlib

/// Décompresse un fichier gzip sans jamais le garder entier en mémoire. Rend le fichier lui-même s’il n’est pas compressé.
func decompresser(_ url: URL) throws -> URL {
    let entree = try FileHandle(forReadingFrom: url)
    defer { try? entree.close() }
    guard try entree.read(upToCount: 2) == Data([0x1F, 0x8B]) else { return url }
    try entree.seek(toOffset: 0)

    let sortie = url.appendingPathExtension("texte")
    FileManager.default.createFile(atPath: sortie.path, contents: nil)
    let ecrire = try FileHandle(forWritingTo: sortie)
    defer { try? ecrire.close() }

    var flux = z_stream()
    guard inflateInit2_(&flux, 47, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { throw ErreurSource.illisible }
    defer { inflateEnd(&flux) }
    var tampon = [UInt8](repeating: 0, count: 1 << 18)
    var etat = Z_OK
    while etat != Z_STREAM_END, var morceau = try entree.read(upToCount: 1 << 17), !morceau.isEmpty {
        try Task.checkCancellation()
        let taille = morceau.count
        try morceau.withUnsafeMutableBytes { (m: UnsafeMutableRawBufferPointer) in
            flux.next_in = m.bindMemory(to: UInt8.self).baseAddress
            flux.avail_in = UInt32(taille)
            repeat {
                let ecrits = try tampon.withUnsafeMutableBufferPointer { t -> Int in
                    flux.next_out = t.baseAddress
                    flux.avail_out = UInt32(t.count)
                    etat = inflate(&flux, Z_NO_FLUSH)
                    guard etat == Z_OK || etat == Z_STREAM_END || etat == Z_BUF_ERROR else { throw ErreurSource.illisible }
                    return t.count - Int(flux.avail_out)
                }
                if ecrits > 0 { try ecrire.write(contentsOf: tampon[0..<ecrits]) }
            } while flux.avail_out == 0 && etat != Z_STREAM_END
        }
    }
    return sortie
}
