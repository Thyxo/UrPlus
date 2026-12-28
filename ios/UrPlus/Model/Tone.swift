// En egen ringetone (iPhonens toner må ikke kopieres). Bruges kun, hvis telefonens egen tone ikke kan læses.
import Foundation

enum Tone {
    static let rate = 22050

    /// 16-bit mono WAV: en rolig, stigende klokke-figur, der kan spilles i ring
    static func wav(seconds: Double = 4) -> Data {
        let n = Int(seconds * Double(rate))
        var mix = [Double](repeating: 0, count: n)
        let notes: [(at: Double, hz: Double)] = [(0, 659.26), (0.18, 830.61), (0.36, 987.77), (0.54, 1318.51), (1.0, 987.77), (1.18, 1318.51),
                                                 (2, 659.26), (2.18, 830.61), (2.36, 987.77), (2.54, 1318.51), (3.0, 987.77), (3.18, 1318.51)]
        for t in notes where t.at < seconds {
            let start = Int(t.at * Double(rate)), len = min(n - start, Int(0.9 * Double(rate)))
            for i in 0..<len {
                let s = Double(i) / Double(rate), w = 2 * Double.pi * t.hz * s
                // Tonen er helt væk, når filen starter forfra
                let end = min(1, Double(n - start - i) / 800)
                mix[start + i] += (sin(w) + 0.35 * sin(2 * w) * exp(-6 * s) + 0.15 * sin(3 * w) * exp(-9 * s)) * exp(-4.5 * s) * min(1, s * 200) * end
            }
        }
        let peak = max(1e-9, mix.map(abs).max() ?? 1)
        return file(mix.map { Int16($0 / peak * 0.85 * 32767) })
    }

    /// Lydløs fil, der holder appen vågen i baggrunden
    static func silence(seconds: Double = 2) -> Data { file([Int16](repeating: 0, count: Int(seconds * Double(rate)))) }

    private static func file(_ s: [Int16]) -> Data {
        var d = Data()
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + s.count * 2)
        d.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(s.count * 2)
        s.withUnsafeBytes { d.append(contentsOf: $0) }
        return d
    }
}

/// Ringetonerne, som de står på dansk iPhone, og filnavnene bag dem
enum Ringtones {
    static let names = ["Radial", "Afgang", "Arpeggio", "Bjerghytte", "Daggry", "Dal", "Drillende", "Firedobling", "Historiefortælling", "Kedel",
                        "Krymmel", "Kvidren", "Lille fugl", "Merkur", "Mælkevejen", "Nyheder", "Refleksion", "Rejse", "Skattejagt", "Skjul", "Skvulp",
                        "Spirende", "Trin", "Trætoppe", "Udfoldelse", "Vippe"]
    static let standard = "Radial"
    static let none = "Ingen"

    private static let english = ["Radial": "Radial", "Afgang": "Departure", "Arpeggio": "Arpeggio", "Bjerghytte": "Chalet", "Daggry": "Daybreak",
                                  "Dal": "Valley", "Drillende": "Tease", "Firedobling": "Quad", "Historiefortælling": "Storytime", "Kedel": "Kettle",
                                  "Krymmel": "Sprinkles", "Kvidren": "Chirp", "Lille fugl": "Little Bird", "Merkur": "Mercury", "Mælkevejen": "Milky Way",
                                  "Nyheder": "Breaking", "Refleksion": "Reflection", "Rejse": "Journey", "Skattejagt": "Scavenger Hunt", "Skjul": "Shelter",
                                  "Skvulp": "Lollygag", "Spirende": "Buoyant", "Trin": "Steps", "Trætoppe": "Canopy", "Udfoldelse": "Unfold", "Vippe": "Seedling"]

    /// Den fil i telefonens mappe, der passer til navnet (fx "Radial-EncoreInfinitum.m4r")
    static func file(_ name: String, in files: [String]) -> String? {
        guard let e = english[name] else { return nil }
        func norm(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        let k = norm(e)
        return files.sorted { $0.count < $1.count }.first { norm(($0 as NSString).deletingPathExtension) == k }
            ?? files.sorted { $0.count < $1.count }.first { norm($0).hasPrefix(k) }
    }
}
