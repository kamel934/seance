import Foundation
import Testing
@testable import VelvoCoeur

/// Ces mots sont déjà gardés sur l’iPhone : en changer un seul effacerait tous les réglages.
@Test func lesFormatsGardesSeRelisent() throws {
    let l = try JSONDecoder().decode([Format].self, from: Data(#"["entiere", "remplir", "etirer", "16:9", "4:3"]"#.utf8))
    #expect(l.map(\.nom) == ["Entière", "Remplir", "Étirer", "16:9", "4:3"])
}

/// Une image 16/9 sur un iPhone couché de 956 sur 440 : entière, elle en couvre 782 de large.
@Test(arguments: [
    (Format.entiere, 1.0, 1.0), (.large, 1.0, 1.0), (.carre, 0.75, 1.0), (.etirer, 1.225, 1.005), (.remplir, 1.225, 1.225),
] as [(Format, Double, Double)]) func chaqueFormatSurUneImageLarge(_ f: Format, _ x: Double, _ y: Double) {
    let e = f.echelle(image: CGSize(width: 1920, height: 1080), place: CGSize(width: 956, height: 440))
    #expect(abs(e.width - x) < 0.003 && abs(e.height - y) < 0.003, "\(e)")
}

/// Une vieille chaîne envoyée en 4/3 alors qu’elle est en 16/9, un film très large vu debout, et une image dont on ne sait encore rien.
@Test(arguments: [
    (Format.large, CGSize(width: 720, height: 540), CGSize(width: 956, height: 440), 1.333, 1.0),
    (.carre, CGSize(width: 720, height: 540), CGSize(width: 956, height: 440), 1.0, 1.0),
    (.large, CGSize(width: 1920, height: 817), CGSize(width: 440, height: 248), 1.0, 1.322),
    (.remplir, CGSize(width: 1920, height: 817), CGSize(width: 440, height: 248), 1.335, 1.335),
    (.etirer, CGSize(), CGSize(width: 440, height: 248), 1.0, 1.0),
    (.etirer, CGSize(width: 1920, height: 1080), CGSize(), 1.0, 1.0),
] as [(Format, CGSize, CGSize, Double, Double)]) func chaqueFormatSurLesAutresImages(_ f: Format, _ image: CGSize, _ place: CGSize, _ x: Double, _ y: Double) {
    let e = f.echelle(image: image, place: place)
    #expect(abs(e.width - x) < 0.003 && abs(e.height - y) < 0.003, "\(e)")
}
