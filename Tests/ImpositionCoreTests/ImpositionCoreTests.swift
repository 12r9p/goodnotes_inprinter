import Foundation
import CoreGraphics
import PDFKit
import Testing
@testable import ImpositionCore

private func createSamplePDF(pageCount: Int, pageSize: CGSize) throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("test_\(UUID().uuidString).pdf")
    var mediaBox = CGRect(origin: .zero, size: pageSize)
    guard let ctx = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else {
        throw NSError(domain: "Test", code: 1)
    }
    for _ in 0..<pageCount {
        ctx.beginPDFPage(nil)
        ctx.setFillColor(CGColor(red: 0.9, green: 0.95, blue: 1.0, alpha: 1.0))
        ctx.fill(mediaBox)
        ctx.setStrokeColor(CGColor(red: 0.2, green: 0.2, blue: 0.8, alpha: 1.0))
        ctx.setLineWidth(4)
        ctx.stroke(mediaBox.insetBy(dx: 10, dy: 10))
        ctx.endPDFPage()
    }
    ctx.closePDF()
    return url
}

@Test("縦向き10ページPDFをA3 9枚(3×3)製版するとA3縦2枚になる")
func portraitNineUpImposition() throws {
    let inputURL = try createSamplePDF(pageCount: 10, pageSize: CGSize(width: 595, height: 842))
    let outputURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("out_9up_\(UUID().uuidString).pdf")
    defer {
        try? FileManager.default.removeItem(at: inputURL)
        try? FileManager.default.removeItem(at: outputURL)
    }

    let result = try PDFImposer.impose(inputURL: inputURL, outputURL: outputURL, layout: .nineUp)
    #expect(result.inputPageCount == 10)
    #expect(result.outputSheetCount == 2)
    #expect(result.orientation == .portrait)

    let outDoc = try #require(PDFDocument(url: outputURL))
    #expect(outDoc.pageCount == 2)
    let bounds = try #require(outDoc.page(at: 0)?.bounds(for: .mediaBox))
    #expect(abs(bounds.width - ImpositionConfig.a3ShortSidePt) < 0.5)
    #expect(abs(bounds.height - ImpositionConfig.a3LongSidePt) < 0.5)
}

@Test("横向き16ページPDFをA3 16枚(4×4)製版するとA3横1枚になる")
func landscapeSixteenUpImposition() throws {
    let inputURL = try createSamplePDF(pageCount: 16, pageSize: CGSize(width: 842, height: 595))
    let outputURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("out_16up_\(UUID().uuidString).pdf")
    defer {
        try? FileManager.default.removeItem(at: inputURL)
        try? FileManager.default.removeItem(at: outputURL)
    }

    let result = try PDFImposer.impose(inputURL: inputURL, outputURL: outputURL, layout: .sixteenUp)
    #expect(result.inputPageCount == 16)
    #expect(result.outputSheetCount == 1)
    #expect(result.orientation == .landscape)

    let outDoc = try #require(PDFDocument(url: outputURL))
    #expect(outDoc.pageCount == 1)
    let bounds = try #require(outDoc.page(at: 0)?.bounds(for: .mediaBox))
    #expect(abs(bounds.width - ImpositionConfig.a3LongSidePt) < 0.5)
    #expect(abs(bounds.height - ImpositionConfig.a3ShortSidePt) < 0.5)
}

@Test("バージョン比較が正しく動作する")
func versionComparator() {
    #expect(VersionComparator.isNewer("v1.0.1", than: "1.0.0"))
    #expect(VersionComparator.isNewer("v1.2.0", than: "v1.1.9"))
    #expect(VersionComparator.isNewer("2.0.0", than: "1.9.9"))
    #expect(!VersionComparator.isNewer("v1.0.0", than: "1.0.0"))
    #expect(!VersionComparator.isNewer("v0.9.9", than: "1.0.0"))
}
