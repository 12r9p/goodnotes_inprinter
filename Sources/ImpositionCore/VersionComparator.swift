import Foundation

/// セマンティックバージョン比較ユーティリティ（GitHub Releases のタグ比較用）
public enum VersionComparator {
    public static func parse(_ version: String) -> [Int] {
        let trimmed = version.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed.hasPrefix("v") || trimmed.hasPrefix("V")
            ? String(trimmed.dropFirst())
            : trimmed
        let mainPart = cleaned.split(separator: "-", maxSplits: 1).first.map(String.init) ?? cleaned
        return mainPart.split(separator: ".").map { Int($0) ?? 0 }
    }

    /// `latest` が `current` より新しいバージョンであれば true を返す
    public static func isNewer(_ latest: String, than current: String) -> Bool {
        let lhs = parse(latest)
        let rhs = parse(current)
        let count = max(lhs.count, rhs.count)
        for i in 0..<count {
            let l = i < lhs.count ? lhs[i] : 0
            let r = i < rhs.count ? rhs[i] : 0
            if l != r {
                return l > r
            }
        }
        return false
    }
}
