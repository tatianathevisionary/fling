/// What the pairing-code field keeps: hex digits only, at most 6, upper case.
/// The keys under A–F on a Russian layout type ф и с в у а; they map back.
public enum PairingCode {
    static let russianLayout: [Character: String] = ["ф": "A", "и": "B", "с": "C", "в": "D", "у": "E", "а": "F"]

    public static func clean(_ input: String) -> String {
        // Mapped as strings: some letters upper-case to two ("ß" → "SS"),
        // which a Character can't hold.
        let mapped = input.lowercased().map { russianLayout[$0] ?? $0.uppercased() }.joined()
        return String(mapped.filter { "0123456789ABCDEF".contains($0) }.prefix(6))
    }
}
