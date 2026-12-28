// Kortstakke til ACAAN (kopi fra Stopwatchplus/src/stacks.js). Nr. 1 = øverste kort med bagsiden op.
import Foundation

enum Stacks {
    static let all: [(id: String, name: String, cards: [String])] = [
        ("mnemonica", "Mnemonica (Tamariz)", split("4C 2H 7D 3C 4H 6D AS 5H 9S 2S QH 3D QC 8H 6S 5S 9H KC 2D JH 3S 8S 6H 10C 5D KD 2C 3H 8D 5C KS JD 8C 10S KH JC 7S 10H AD 4S 7H 4D AC 9C JS QD 7C QS 10D 6C AH 9D")),
        ("aronson", "Aronson", split("JS KC 5C 2H 9S AS 3H 6C 8D AC 10S 5H 2D KD 7D 8C 3S AD 7S 5S QD AH 8S 3D 7H QH 5D 7C 4H KH 4D 10D JC JH 10C JD 4S QS 10H 4C 2C 9D 6H 6D KS 3C 9H 2S 6S QC 9C 8H")),
        ("stebbins", "Si Stebbins (+3, CHaSeD)", (0..<52).map { i in
            ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"][(i * 3) % 13] + ["C", "H", "S", "D"][i % 4]
        }),
    ]

    private static func split(_ s: String) -> [String] { s.split(separator: " ").map(String.init) }

    static func parse(_ text: String) -> [String]? {
        let c = text.split(whereSeparator: { " ,;\n\t".contains($0) }).map { Card.parse(String($0))?.code }
        guard c.count == 52, !c.contains(nil), Set(c).count == 52 else { return nil }
        return c.compactMap { $0 }
    }

    static func cards(_ id: String, custom: String) -> [String]? {
        id == "custom" ? parse(custom) : all.first { $0.id == id }?.cards
    }

    static func position(_ card: String, in cards: [String], offset: Int, fromBottom: Bool) -> Int? {
        cards.firstIndex(of: card).map { (fromBottom ? 52 - $0 : $0 + 1) + offset }
    }
}

/// Ord → Cryptext-cifre (kopi af NoterPlus/src/cryptext.js: samme tabel og samme valg af store og små bogstaver)
enum Cryptext {
    private static let strong = "A8 B8 D0 E3 F1 G9 I1 L7 N4 O0 Q0 R21 S5 T1 V1 Y3 Z2 a0 b9 f8 g6 h4 i1 k71 l1 m41 n4 o0 q6 r1 s5 t7 u0 v1 y5 z2"
    private static let weak = "C0 H4 J1 K71 M41 P0 U0 W14 X4 c0 d9 e2 j1 p0 w14 x4"

    private static let table: [Character: (digits: String, score: Double)] = {
        var t: [Character: (String, Double)] = [:]
        for (list, score) in [(strong, 0.9), (weak, 0.5)] {
            for i in list.split(separator: " ") { t[i.first!] = (String(i.dropFirst()), score) }
        }
        return t
    }()

    static func digits(_ word: String) -> String {
        var out: [String] = []
        for ch in word.precomposedStringWithCanonicalMapping {
            guard let up = ch.uppercased().first, let lo = ch.lowercased().first, table[up] != nil || table[lo] != nil else { continue }
            func rate(_ c: Character) -> Double { (table[c]?.score ?? 0) - (table[c]?.digits == "0" ? 0.6 : 0) }
            let u = rate(up), l = rate(lo)
            let pick = u == l ? (table[ch] != nil ? ch : (table[up]?.score ?? 0) > 0 ? up : lo) : u > l ? up : lo
            out.append(table[pick]?.digits ?? "")
        }
        return out.reversed().joined()
    }
}
