import Foundation

/// "These two must not draw each other" pairs (letsraffle-api#82).
///
/// A draw is possible when every person can give to someone other than themselves and their
/// pairs, with nobody receiving twice: a perfect matching from givers to receivers. The API
/// decides the same way; this copy lets the app warn before sending.
enum ExclusionMath {
    /// `pairs` are indexes into `0..<count`.
    static func isPossible(count: Int, pairs: [(Int, Int)]) -> Bool {
        guard count >= 2 else { return false }
        var blocked = Set<[Int]>()
        for (a, b) in pairs where a != b { blocked.insert([min(a, b), max(a, b)]) }
        let options: [[Int]] = (0..<count).map { giver in
            (0..<count).filter { $0 != giver && !blocked.contains([min(giver, $0), max(giver, $0)]) }
        }
        var giverOf = [Int?](repeating: nil, count: count)

        func augment(_ giver: Int, _ seen: inout [Bool]) -> Bool {
            for receiver in options[giver] where !seen[receiver] {
                seen[receiver] = true
                if giverOf[receiver] == nil || augment(giverOf[receiver]!, &seen) {
                    giverOf[receiver] = giver
                    return true
                }
            }
            return false
        }

        for giver in 0..<count {
            var seen = [Bool](repeating: false, count: count)
            if !augment(giver, &seen) { return false }
        }
        return true
    }
}
