import Foundation

/// Removes ANSI CSI escape sequences from a string. Used by the parser and
/// by UI consumers that display raw shell output so users never see noise
/// like `\u{1B}[0;32m` in their logs.
public enum ANSIStripper {
    public static func strip(_ raw: String) -> String {
        var output = ""
        output.reserveCapacity(raw.count)
        var iterator = raw.unicodeScalars.makeIterator()
        while let scalar = iterator.next() {
            if scalar == UnicodeScalar(0x1B), let next = iterator.next(), next == "[" {
                while let final = iterator.next() {
                    if final.value >= 0x40 && final.value <= 0x7E { break }
                }
            } else {
                output.unicodeScalars.append(scalar)
            }
        }
        return output
    }
}
