import Foundation
import CoreGraphics
import PDFKit

public enum PDFImposerError: LocalizedError {
    case unreadablePDF(URL)
    case emptyPDF(URL)
    case contextCreationFailed(URL)
    case pageRenderFailed(Int)

    public var errorDescription: String? {
        switch self {
        case .unreadablePDF(let url):
            return "PDFを読み込めませんでした: \(url.lastPathComponent)"
        case .emptyPDF(let url):
            return "PDFにページが含まれていません: \(url.lastPathComponent)"
        case .contextCreationFailed(let url):
            return "出力PDFを作成できませんでした: \(url.lastPathComponent)"
        case .pageRenderFailed(let index):
            return "ページ \(index + 1) の処理に失敗しました"
        }
    }
}

public enum SheetOrientation: Sendable, Equatable {
    case portrait
    case landscape

    public var a3SizePt: CGSize {
        switch self {
        case .portrait:
            return CGSize(width: ImpositionConfig.a3ShortSidePt, height: ImpositionConfig.a3LongSidePt)
        case .landscape:
            return CGSize(width: ImpositionConfig.a3LongSidePt, height: ImpositionConfig.a3ShortSidePt)
        }
    }

    public var displayName: String {
        switch self {
        case .portrait: return "A3 縦"
        case .landscape: return "A3 横"
        }
    }
}

public struct PDFMetadata: Sendable {
    public let url: URL
    public let pageCount: Int
    public let orientation: SheetOrientation
    public let firstPageSizePt: CGSize

    public func outputSheetCount(for layout: ImpositionLayout) -> Int {
        guard pageCount > 0 else { return 0 }
        return (pageCount + layout.pagesPerSheet - 1) / layout.pagesPerSheet
    }
}

public struct ImpositionResult: Sendable {
    public let outputURL: URL
    public let inputPageCount: Int
    public let outputSheetCount: Int
    public let orientation: SheetOrientation
    public let layout: ImpositionLayout
}

public enum PDFImposer {
    /// 入力PDFのメタデータ（ページ数・向き）を取得する
    public static func inspect(url: URL) throws -> PDFMetadata {
        guard let document = PDFDocument(url: url) else {
            throw PDFImposerError.unreadablePDF(url)
        }
        let pageCount = document.pageCount
        guard pageCount > 0, let firstPage = document.page(at: 0) else {
            throw PDFImposerError.emptyPDF(url)
        }

        let visualSize = visualPageSize(for: firstPage)
        let orientation: SheetOrientation = visualSize.width > visualSize.height ? .landscape : .portrait

        return PDFMetadata(
            url: url,
            pageCount: pageCount,
            orientation: orientation,
            firstPageSizePt: visualSize
        )
    }

    /// 出力ファイルパスを生成（同名ファイルが存在する場合は連番を付与）
    public static func uniqueOutputURL(for inputURL: URL, layout: ImpositionLayout, in directory: URL) -> URL {
        let baseName = inputURL.deletingPathExtension().lastPathComponent
        let suffix = layout.fileSuffix
        let fm = FileManager.default

        var candidate = directory.appendingPathComponent("\(baseName)\(suffix).pdf")
        var counter = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(baseName)\(suffix) (\(counter)).pdf")
            counter += 1
        }
        return candidate
    }

    /// 共有メニュー用の一時ファイルパスを生成
    public static func temporaryOutputURL(for inputURL: URL, layout: ImpositionLayout) -> URL {
        let baseName = inputURL.deletingPathExtension().lastPathComponent
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GoodNotesInprinter", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        return tempDir.appendingPathComponent("\(baseName)\(layout.fileSuffix).pdf")
    }

    /// PDFをA3（9枚 / 16枚）に製版（N-up面付け）して出力する
    public static func impose(
        inputURL: URL,
        outputURL: URL,
        layout: ImpositionLayout,
        outerMarginPt: CGFloat = ImpositionConfig.outerMarginPt,
        cellSpacingPt: CGFloat = ImpositionConfig.cellSpacingPt
    ) throws -> ImpositionResult {
        guard let document = PDFDocument(url: inputURL) else {
            throw PDFImposerError.unreadablePDF(inputURL)
        }
        let pageCount = document.pageCount
        guard pageCount > 0, let firstPage = document.page(at: 0) else {
            throw PDFImposerError.emptyPDF(inputURL)
        }

        let firstVisualSize = visualPageSize(for: firstPage)
        let orientation: SheetOrientation = firstVisualSize.width > firstVisualSize.height ? .landscape : .portrait
        let sheetSize = orientation.a3SizePt
        var mediaBox = CGRect(origin: .zero, size: sheetSize)

        let parentDir = outputURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)

        guard let context = CGContext(outputURL as CFURL, mediaBox: &mediaBox, nil) else {
            throw PDFImposerError.contextCreationFailed(outputURL)
        }

        let cols = layout.columns
        let rows = layout.rows
        let perSheet = layout.pagesPerSheet
        let sheetCount = (pageCount + perSheet - 1) / perSheet

        let usableWidth = sheetSize.width - outerMarginPt * 2 - cellSpacingPt * CGFloat(cols - 1)
        let usableHeight = sheetSize.height - outerMarginPt * 2 - cellSpacingPt * CGFloat(rows - 1)
        let cellWidth = usableWidth / CGFloat(cols)
        let cellHeight = usableHeight / CGFloat(rows)

        for sheetIndex in 0..<sheetCount {
            context.beginPDFPage(nil)

            // 白背景
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(mediaBox)

            let startPage = sheetIndex * perSheet
            let endPage = min(startPage + perSheet, pageCount)

            for pageIndex in startPage..<endPage {
                guard let pdfPage = document.page(at: pageIndex),
                      let cgPage = pdfPage.pageRef else {
                    throw PDFImposerError.pageRenderFailed(pageIndex)
                }

                let slot = pageIndex - startPage
                let col = slot % cols
                let row = slot / cols // 0 = 最上段

                // CoreGraphics は左下原点のため、上段から下段へ配置する
                let cellX = outerMarginPt + CGFloat(col) * (cellWidth + cellSpacingPt)
                let cellY = sheetSize.height - outerMarginPt - CGFloat(row + 1) * cellHeight - CGFloat(row) * cellSpacingPt
                let cellRect = CGRect(x: cellX, y: cellY, width: cellWidth, height: cellHeight)

                drawPage(cgPage, into: cellRect, in: context)
            }

            context.endPDFPage()
        }

        context.closePDF()

        return ImpositionResult(
            outputURL: outputURL,
            inputPageCount: pageCount,
            outputSheetCount: sheetCount,
            orientation: orientation,
            layout: layout
        )
    }

    /// 回転を考慮したページの見た目サイズを取得
    public static func visualPageSize(for page: PDFPage) -> CGSize {
        if let cgPage = page.pageRef {
            return visualPageSize(for: cgPage)
        }
        let bounds = page.bounds(for: .cropBox)
        let rot = ((page.rotation % 360) + 360) % 360
        if rot == 90 || rot == 270 {
            return CGSize(width: bounds.height, height: bounds.width)
        }
        return bounds.size
    }

    public static func visualPageSize(for cgPage: CGPDFPage) -> CGSize {
        let cropBox = cgPage.getBoxRect(.cropBox)
        let rot = ((cgPage.rotationAngle % 360) + 360) % 360
        if rot == 90 || rot == 270 {
            return CGSize(width: cropBox.height, height: cropBox.width)
        }
        return cropBox.size
    }

    /// 元の縦横比を厳密に保持したまま cellRect 内に中央配置で描画する
    private static func drawPage(_ cgPage: CGPDFPage, into cellRect: CGRect, in context: CGContext) {
        let cropBox = cgPage.getBoxRect(.cropBox)
        guard cropBox.width > 0, cropBox.height > 0 else { return }

        let rot = ((cgPage.rotationAngle % 360) + 360) % 360
        let visualSize = visualPageSize(for: cgPage)
        guard visualSize.width > 0, visualSize.height > 0 else { return }

        let scale = min(cellRect.width / visualSize.width, cellRect.height / visualSize.height)
        let drawWidth = visualSize.width * scale
        let drawHeight = visualSize.height * scale
        let targetRect = CGRect(
            x: cellRect.midX - drawWidth / 2.0,
            y: cellRect.midY - drawHeight / 2.0,
            width: drawWidth,
            height: drawHeight
        )

        context.saveGState()
        context.clip(to: targetRect)
        context.translateBy(x: targetRect.midX, y: targetRect.midY)
        context.scaleBy(x: scale, y: scale)
        if rot != 0 {
            // PDFのrotationAngleは時計回り、CoreGraphicsのrotateは反時計回りのため符号反転
            context.rotate(by: -CGFloat(rot) * .pi / 180.0)
        }
        context.translateBy(x: -cropBox.midX, y: -cropBox.midY)
        context.drawPDFPage(cgPage)
        context.restoreGState()
    }
}
