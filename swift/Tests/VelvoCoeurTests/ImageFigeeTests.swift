import Foundation
import Testing
@testable import VelvoCoeur

/// Une valeur par seconde : les images que le lecteur dit avoir montrées. Rend les secondes où il faut agir, et comment.
private func suivre(_ images: [Double], position: (Int) -> Double = { Double($0) }) -> [String] {
    var f = ImageFigee()
    return images.enumerated().compactMap { i, n in f.regarder(position: position(i), images: n, le: Date(timeIntervalSince1970: Double(i))).map { "\(i) \($0)" } }
}
private func pendant(_ s: Int, _ images: Double) -> [Double] { Array(repeating: images, count: s) }

@Test func uneImageQuiBougeEstLaisseeTranquille() {
    #expect(suivre(pendant(100, 25)).isEmpty)
    // Un iPhone débordé en saute deux ou trois secondes de suite.
    #expect(suivre([0, 0, 25, 0, 0, 3, 0, 0, 0, 12]).isEmpty)
}

@Test func uneImageFigeeEstRattacheeAvantDeRepartir() {
    #expect(suivre([30] + pendant(4, 0) + pendant(30, 25)) == ["4 rattacher"])
    // Quoi que l’on tente, elle ne revient pas : trois fois, puis on n’insiste plus.
    #expect(suivre([30] + pendant(100, 0)) == ["4 rattacher", "8 repartir", "12 repartir"])
}

/// Peut-être ne compte-t-il pas les images de cette vidéo-là.
@Test func unCompteToujoursNulNeVautQuUnEssai() { #expect(suivre(pendant(300, 0)) == ["3 rattacher"]) }

@Test func uneVideoQuiAttendLaSuiteNEstPasFigee() {
    #expect(suivre([25, 25] + pendant(30, 0), position: { Double(min($0, 2)) }).isEmpty)
}

/// Le son de l’iPhone tarde parfois à venir, et la lecture reste sur place en se disant partie.
@Test func uneLectureResteeSurPlaceNEstPasFigee() {
    var f = ImageFigee()
    for (t, position) in [(0.0, 12.0), (22, 12.2), (23, 13.2), (24, 14.2)] {
        #expect(f.regarder(position: position, images: 0, le: Date(timeIntervalSince1970: t)) == nil)
    }
}

@Test func apresUneMinuteSansSouciOnRecommence() {
    #expect(suivre([25] + pendant(14, 0) + pendant(60, 25) + pendant(5, 0)).last == "78 rattacher")
    #expect(suivre([25] + pendant(14, 0) + pendant(40, 25) + pendant(14, 0)).count == 3)
}

@Test func uneImageCacheeNeComptePas() {
    var f = ImageFigee()
    for s in 0..<20 {
        #expect(f.regarder(position: Double(s), images: 0, le: Date(timeIntervalSince1970: Double(s))) == nil)
        if s % 3 == 2 { f.oublier() }
    }
}
