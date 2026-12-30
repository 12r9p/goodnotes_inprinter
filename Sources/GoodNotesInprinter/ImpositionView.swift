import AppKit
import ImpositionCore

/// A3製版ダイアログのメインビュー（純粋なAppKit実装）
@MainActor
final class ImpositionContentView: NSView {
    private let metadata: PDFMetadata
    private let onClose: () -> Void

    private var selectedLayout: ImpositionLayout = .nineUp
    private var isProcessing = false
    private var savedURL: URL?

    private var cardNineUp: LayoutCardButton!
    private var cardSixteenUp: LayoutCardButton!
    private var statusRow: NSStackView!
    private var statusIcon: NSImageView!
    private var statusLabel: NSTextField!
    private var revealButton: NSButton!
    private var shareButton: NSButton!
    private var saveButton: NSButton!
    private var spinner: NSProgressIndicator!

    init(metadata: PDFMetadata, onClose: @escaping () -> Void) {
        self.metadata = metadata
        self.onClose = onClose
        super.init(frame: NSRect(x: 0, y: 0, width: 450, height: 290))
        setupUI()
        updateSelectionState()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        let rootStack = NSStackView()
        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 14
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rootStack)

        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: topAnchor, constant: 20),
            rootStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            rootStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            rootStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -20),
            widthAnchor.constraint(equalToConstant: 450)
        ])

        // 1. ヘッダー：対象PDF情報
        let headerRow = NSStackView()
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.spacing = 12

        let docIcon = NSImageView()
        let iconConfig = NSImage.SymbolConfiguration(pointSize: 30, weight: .regular)
        docIcon.image = NSImage(systemSymbolName: "doc.richtext.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(iconConfig)
        docIcon.contentTintColor = .controlAccentColor
        docIcon.setContentHuggingPriority(.required, for: .horizontal)

        let titleLabel = NSTextField(labelWithString: metadata.url.lastPathComponent)
        titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.maximumNumberOfLines = 1

        let subtitleLabel = NSTextField(
            labelWithString: "\(metadata.pageCount) ページ ・ \(metadata.orientation.displayName)（縦横比を継承）"
        )
        subtitleLabel.font = .systemFont(ofSize: 12)
        subtitleLabel.textColor = .secondaryLabelColor

        let headerTextStack = NSStackView(views: [titleLabel, subtitleLabel])
        headerTextStack.orientation = .vertical
        headerTextStack.alignment = .leading
        headerTextStack.spacing = 2

        headerRow.addArrangedSubview(docIcon)
        headerRow.addArrangedSubview(headerTextStack)
        rootStack.addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        rootStack.addArrangedSubview(makeSeparator(widthAnchorTo: rootStack))

        // 2. 製版レイアウト選択（9枚 / 16枚）
        let sectionLabel = NSTextField(labelWithString: "製版レイアウトを選択")
        sectionLabel.font = .systemFont(ofSize: 12, weight: .medium)
        sectionLabel.textColor = .secondaryLabelColor
        rootStack.addArrangedSubview(sectionLabel)

        cardNineUp = LayoutCardButton(
            layout: .nineUp,
            orientation: metadata.orientation,
            sheetCount: metadata.outputSheetCount(for: .nineUp)
        ) { [weak self] in
            self?.selectLayout(.nineUp)
        }
        cardSixteenUp = LayoutCardButton(
            layout: .sixteenUp,
            orientation: metadata.orientation,
            sheetCount: metadata.outputSheetCount(for: .sixteenUp)
        ) { [weak self] in
            self?.selectLayout(.sixteenUp)
        }

        let cardsRow = NSStackView(views: [cardNineUp, cardSixteenUp])
        cardsRow.orientation = .horizontal
        cardsRow.distribution = .fillEqually
        cardsRow.spacing = 12
        rootStack.addArrangedSubview(cardsRow)
        cardsRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true
        cardsRow.heightAnchor.constraint(equalToConstant: 112).isActive = true

        // 3. ステータス行（保存完了・エラー時に表示）
        statusIcon = NSImageView()
        statusIcon.setContentHuggingPriority(.required, for: .horizontal)

        statusLabel = NSTextField(labelWithString: "")
        statusLabel.font = .systemFont(ofSize: 11.5)
        statusLabel.lineBreakMode = .byTruncatingMiddle

        revealButton = NSButton(title: "Finderで表示", target: self, action: #selector(revealInFinderAction))
        revealButton.bezelStyle = .inline
        revealButton.font = .systemFont(ofSize: 11.5, weight: .medium)
        revealButton.isHidden = true
        revealButton.setContentHuggingPriority(.required, for: .horizontal)

        let statusSpacer = NSView()
        statusSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        statusRow = NSStackView(views: [statusIcon, statusLabel, statusSpacer, revealButton])
        statusRow.orientation = .horizontal
        statusRow.alignment = .centerY
        statusRow.spacing = 6
        statusRow.isHidden = true
        rootStack.addArrangedSubview(statusRow)
        statusRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        rootStack.addArrangedSubview(makeSeparator(widthAnchorTo: rootStack))

        // 4. アクションボタン行
        let closeButton = NSButton(title: "閉じる", target: self, action: #selector(closeAction))
        closeButton.bezelStyle = .rounded
        closeButton.keyEquivalent = "\u{1b}" // Esc

        spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false

        shareButton = NSButton(title: "共有メニューを開く", target: self, action: #selector(shareAction(_:)))
        shareButton.bezelStyle = .rounded
        shareButton.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: nil)
        shareButton.imagePosition = .imageLeading

        saveButton = NSButton(title: "ダウンロードに保存", target: self, action: #selector(saveAction))
        saveButton.bezelStyle = .rounded
        saveButton.image = NSImage(systemSymbolName: "arrow.down.doc", accessibilityDescription: nil)
        saveButton.imagePosition = .imageLeading
        saveButton.keyEquivalent = "\r" // Return
        saveButton.contentTintColor = nil
        if #available(macOS 11.0, *) {
            saveButton.hasDestructiveAction = false
        }

        let buttonSpacer = NSView()
        buttonSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let footerRow = NSStackView(views: [closeButton, spinner, buttonSpacer, shareButton, saveButton])
        footerRow.orientation = .horizontal
        footerRow.alignment = .centerY
        footerRow.spacing = 8
        rootStack.addArrangedSubview(footerRow)
        footerRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true
    }

    private func makeSeparator(widthAnchorTo parent: NSView) -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(box)
        box.widthAnchor.constraint(equalTo: parent.widthAnchor).isActive = true
        return box
    }

    private func selectLayout(_ layout: ImpositionLayout) {
        selectedLayout = layout
        savedURL = nil
        statusRow.isHidden = true
        updateSelectionState()
    }

    private func updateSelectionState() {
        cardNineUp.isSelectedCard = (selectedLayout == .nineUp)
        cardSixteenUp.isSelectedCard = (selectedLayout == .sixteenUp)
    }

    private func setProcessing(_ processing: Bool) {
        isProcessing = processing
        saveButton.isEnabled = !processing
        shareButton.isEnabled = !processing
        cardNineUp.isEnabled = !processing
        cardSixteenUp.isEnabled = !processing
        if processing {
            spinner.startAnimation(nil)
        } else {
            spinner.stopAnimation(nil)
        }
    }

    private func showSuccess(message: String, url: URL?) {
        savedURL = url
        statusIcon.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)
        statusIcon.contentTintColor = .systemGreen
        statusLabel.stringValue = message
        statusLabel.textColor = .systemGreen
        revealButton.isHidden = (url == nil)
        statusRow.isHidden = false
    }

    private func showError(message: String) {
        savedURL = nil
        statusIcon.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)
        statusIcon.contentTintColor = .systemRed
        statusLabel.stringValue = message
        statusLabel.textColor = .systemRed
        revealButton.isHidden = true
        statusRow.isHidden = false
    }

    @objc private func closeAction() {
        onClose()
    }

    @objc private func revealInFinderAction() {
        if let savedURL {
            NSWorkspace.shared.activateFileViewerSelecting([savedURL])
            onClose()
        }
    }

    @objc private func saveAction() {
        guard !isProcessing else { return }
        setProcessing(true)
        statusRow.isHidden = true

        let inputURL = metadata.url
        let layout = selectedLayout
        let outputDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
        let outputURL = PDFImposer.uniqueOutputURL(for: inputURL, layout: layout, in: outputDir)

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let result = try PDFImposer.impose(inputURL: inputURL, outputURL: outputURL, layout: layout)
                DispatchQueue.main.async {
                    self.setProcessing(false)
                    self.showSuccess(
                        message: "保存しました: \(result.outputURL.lastPathComponent)",
                        url: result.outputURL
                    )
                }
            } catch {
                DispatchQueue.main.async {
                    self.setProcessing(false)
                    self.showError(message: error.localizedDescription)
                }
            }
        }
    }

    @objc private func shareAction(_ sender: NSButton) {
        guard !isProcessing else { return }
        setProcessing(true)
        statusRow.isHidden = true

        let inputURL = metadata.url
        let layout = selectedLayout
        let tempURL = PDFImposer.temporaryOutputURL(for: inputURL, layout: layout)

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let result = try PDFImposer.impose(inputURL: inputURL, outputURL: tempURL, layout: layout)
                DispatchQueue.main.async {
                    self.setProcessing(false)
                    let picker = NSSharingServicePicker(items: [result.outputURL])
                    picker.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
                }
            } catch {
                DispatchQueue.main.async {
                    self.setProcessing(false)
                    self.showError(message: error.localizedDescription)
                }
            }
        }
    }
}

/// 9枚(3×3) / 16枚(4×4) を選ぶカード型ボタン
private final class LayoutCardButton: NSControl {
    private let layout: ImpositionLayout
    private let orientation: SheetOrientation
    private let onClick: () -> Void

    var isSelectedCard: Bool = false {
        didSet { needsDisplay = true }
    }

    init(layout: ImpositionLayout, orientation: SheetOrientation, sheetCount: Int, onClick: @escaping () -> Void) {
        self.layout = layout
        self.orientation = orientation
        self.onClick = onClick
        super.init(frame: .zero)

        wantsLayer = true
        layer?.cornerRadius = 10

        let preview = GridPreviewView(
            columns: layout.columns,
            rows: layout.rows,
            isLandscape: orientation == .landscape
        )
        preview.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = NSTextField(labelWithString: layout.displayName)
        titleLabel.font = .systemFont(ofSize: 13.5, weight: .semibold)
        titleLabel.alignment = .center

        let subtitleLabel = NSTextField(labelWithString: "出力: \(sheetCount) 枚")
        subtitleLabel.font = .systemFont(ofSize: 11.5)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.alignment = .center

        let stack = NSStackView(views: [preview, titleLabel, subtitleLabel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            preview.widthAnchor.constraint(equalToConstant: 56),
            preview.heightAnchor.constraint(equalToConstant: 44),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10)
        if isSelectedCard {
            NSColor.controlAccentColor.withAlphaComponent(0.14).setFill()
            path.fill()
            NSColor.controlAccentColor.setStroke()
            path.lineWidth = 2.0
            path.stroke()
        } else {
            NSColor.controlBackgroundColor.setFill()
            path.fill()
            NSColor.separatorColor.setStroke()
            path.lineWidth = 1.0
            path.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        onClick()
    }
}

/// 3×3 / 4×4 グリッドのミニプレビュー描画ビュー
private final class GridPreviewView: NSView {
    private let columns: Int
    private let rows: Int
    private let isLandscape: Bool

    init(columns: Int, rows: Int, isLandscape: Bool) {
        self.columns = columns
        self.rows = rows
        self.isLandscape = isLandscape
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let aspect: CGFloat = isLandscape ? (420.0 / 297.0) : (297.0 / 420.0)
        var pageW = bounds.width - 2
        var pageH = pageW / aspect
        if pageH > bounds.height - 2 {
            pageH = bounds.height - 2
            pageW = pageH * aspect
        }
        let pageRect = NSRect(
            x: bounds.midX - pageW / 2,
            y: bounds.midY - pageH / 2,
            width: pageW,
            height: pageH
        )

        let outerPath = NSBezierPath(roundedRect: pageRect, xRadius: 3, yRadius: 3)
        NSColor.textBackgroundColor.setFill()
        outerPath.fill()
        NSColor.secondaryLabelColor.withAlphaComponent(0.5).setStroke()
        outerPath.lineWidth = 1.0
        outerPath.stroke()

        let pad: CGFloat = 3.5
        let gap: CGFloat = 1.8
        let innerW = pageRect.width - pad * 2 - gap * CGFloat(columns - 1)
        let innerH = pageRect.height - pad * 2 - gap * CGFloat(rows - 1)
        let cellW = innerW / CGFloat(columns)
        let cellH = innerH / CGFloat(rows)

        NSColor.controlAccentColor.withAlphaComponent(0.65).setFill()
        for r in 0..<rows {
            for c in 0..<columns {
                let x = pageRect.minX + pad + CGFloat(c) * (cellW + gap)
                let y = pageRect.maxY - pad - CGFloat(r + 1) * cellH - CGFloat(r) * gap
                let cellRect = NSRect(x: x, y: y, width: cellW, height: cellH)
                NSBezierPath(roundedRect: cellRect, xRadius: 0.8, yRadius: 0.8).fill()
            }
        }
    }
}
