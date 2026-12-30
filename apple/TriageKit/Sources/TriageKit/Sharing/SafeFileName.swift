import Foundation

/// File names made of words from the server.
public enum SafeFileName {
    private static let longest = 60

    /// A safe name for a file. `ending` is added when the name has none. With `replacesEnding`, it takes
    /// the place of the name's own.
    public static func file(
        _ name: String?, fallback: String, ending: String? = nil, replacesEnding: Bool = false
    ) -> String {
        // Besides the signs that mean something in a path, invisible ones: they can show a name backward.
        let clean = (name ?? "").replacing(/[\p{C}\/\\:*?"<>|]+/, with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        var own: String?
        if let match = clean.firstMatch(of: /\.([A-Za-z0-9]{1,5})$/) { own = String(match.1) }
        let base = shortened(own.map { String(clean.dropLast($0.count + 1)) } ?? clean, to: longest)
        let used = own == nil || (replacesEnding && ending != nil) ? ending : own
        return (base.isEmpty ? fallback : base) + (used.map { "." + $0 } ?? "")
    }

    /// The title of a message as a file name without an ending. Only words and numbers stay.
    public static func title(_ title: String) -> String {
        shortened(title.replacing(/[^\p{L}\p{M}\p{N}_\-]+/, with: " "), to: 50)
    }

    /// Adds a number to a name that is already taken, and takes it. Names that differ only in case count
    /// as the same.
    public static func unique(_ name: String, taken: inout Set<String>) -> String {
        let ending = (name as NSString).pathExtension
        let base = ending.isEmpty ? name : String(name.dropLast(ending.count + 1))
        var candidate = name
        var number = 2
        while !taken.insert(candidate.lowercased()).inserted {
            candidate = "\(base) (\(number))" + (ending.isEmpty ? "" : ".\(ending)")
            number += 1
        }
        return candidate
    }

    /// Counts characters, and also bytes, which the file system limits.
    private static func shortened(_ text: String, to length: Int) -> String {
        var text = text.trimmingCharacters(in: .whitespaces).prefix(length)
        while text.utf8.count > 200 { text.removeLast() }
        return text.trimmingCharacters(in: .whitespaces)
    }
}
