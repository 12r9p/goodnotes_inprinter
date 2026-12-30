import Foundation
import CoreGraphics

/// アプリ全体の設定
public enum AppConfig {
    public static let appName = "GoodNotes Inprinter"
    public static let bundleIdentifier = "com.12r9p.goodnotes-inprinter"
    public static let shareExtensionBundleIdentifier = "com.12r9p.goodnotes-inprinter.share-extension"
    public static let urlScheme = "goodnotes-inprinter"
    public static let githubOwner = "12r9p"
    public static let githubRepo = "goodnotes_inprinter"
    public static let releaseAssetName = "GoodNotesInprinter.app.zip"
    public static let quickActionName = "A3製版 (GoodNotes Inprinter)"
}

/// 製版（面付け）の余白・用紙サイズ設定
/// ※ 余白を調整したい場合はここの値を変更して再ビルドしてください。
public enum ImpositionConfig {
    /// 1mm あたりのポイント数 (72 pt / 25.4 mm)
    public static let pointsPerMM: CGFloat = 72.0 / 25.4

    /// A3 短辺 (mm)
    public static let a3ShortSideMM: CGFloat = 297.0
    /// A3 長辺 (mm)
    public static let a3LongSideMM: CGFloat = 420.0

    /// 用紙外側の余白 (mm) — 上下左右共通
    public static let outerMarginMM: CGFloat = 5.0

    /// 各ページ（セル）同士の間隔 (mm) — 縦横共通
    public static let cellSpacingMM: CGFloat = 2.0

    public static var a3ShortSidePt: CGFloat { a3ShortSideMM * pointsPerMM }
    public static var a3LongSidePt: CGFloat { a3LongSideMM * pointsPerMM }
    public static var outerMarginPt: CGFloat { outerMarginMM * pointsPerMM }
    public static var cellSpacingPt: CGFloat { cellSpacingMM * pointsPerMM }
}

/// 面付けレイアウトの種類
public enum ImpositionLayout: Int, CaseIterable, Identifiable, Sendable {
    case nineUp = 9
    case sixteenUp = 16

    public var id: Int { rawValue }

    public var columns: Int {
        switch self {
        case .nineUp: return 3
        case .sixteenUp: return 4
        }
    }

    public var rows: Int {
        switch self {
        case .nineUp: return 3
        case .sixteenUp: return 4
        }
    }

    public var pagesPerSheet: Int { columns * rows }

    public var displayName: String {
        switch self {
        case .nineUp: return "A3 9枚 (3×3)"
        case .sixteenUp: return "A3 16枚 (4×4)"
        }
    }

    public var fileSuffix: String {
        switch self {
        case .nineUp: return "_A3_9up"
        case .sixteenUp: return "_A3_16up"
        }
    }
}
