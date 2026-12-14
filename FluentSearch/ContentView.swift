import SwiftUI
import AppKit

// MARK: - SwiftUIの入口

struct ContentView: View {
    var body: some View {
        FluentPanel()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct FluentPanel: NSViewRepresentable {
    func makeNSView(context: Context) -> FluentPanelView {
        FluentPanelView(frame: .zero)
    }

    func updateNSView(
        _ nsView: FluentPanelView,
        context: Context
    ) {
        // 画面の状態はAppKit側で管理します。
    }
}

// MARK: - データ

private enum IconStyle: String, CaseIterable {
    case resizable = "Resizable"
    case regular = "Regular"
    case filled = "Filled"
    case light = "Light"
    case segoeUISymbol = "SegoeUI Symbol"
    case segoeFluent = "Segoe Fluent"

    var resourceName: String {
        switch self {
        case .resizable, .regular, .filled, .light:
            return "FluentSystemIcons-\(rawValue)"

        case .segoeUISymbol:
            return "segoe-ui-symbol-font"

        case .segoeFluent:
            return "segoe-fluent-icons-font"
        }
    }

    var usesHexCodepoint: Bool {
        switch self {
        case .segoeUISymbol, .segoeFluent:
            return true

        case .resizable, .regular, .filled, .light:
            return false
        }
    }

    var fontCandidates: [String] {
        switch self {
        case .resizable, .regular, .filled, .light:
            let baseName = resourceName

            return [
                baseName,
                "\(baseName)-Regular",
                "\(baseName) Regular"
            ]

        case .segoeUISymbol:
            return [
                "SegoeUISymbol",
                "Segoe UI Symbol"
            ]

        case .segoeFluent:
            return [
                "SegoeFluentIcons",
                "Segoe Fluent Icons"
            ]
        }
    }
}

private struct IconItem {
    let key: String
    let searchKey: String
    let codePoint: UInt32
    let character: String

    init?(key: String, codePoint: UInt32) {
        guard let scalar = UnicodeScalar(codePoint) else {
            return nil
        }

        self.key = key
        self.searchKey = Self.makeSearchKey(from: key)
        self.codePoint = codePoint
        self.character = String(scalar)
    }

    private static func makeSearchKey(from key: String) -> String {
        var separated = ""

        for scalar in key.unicodeScalars {
            let string = String(scalar)

            if string == "_" || string == "-" || string == "." || string == "/" {
                separated.append(" ")
                continue
            }

            if scalar.properties.isUppercase && !separated.isEmpty {
                let last = separated.last
                if last != " " {
                    separated.append(" ")
                }
            }

            separated.append(string)
        }

        let spaced = separated
            .lowercased()
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let compact = key
            .lowercased()

        return spaced + " " + compact
    }
}
// MARK: - メイン画面

private final class FluentPanelView: NSView, NSTextFieldDelegate {
    private let tabStyles: [IconStyle] = IconStyle.allCases.filter {
        $0 != .segoeUISymbol
    }
    private let queryField = NSTextField()
    private let searchButton = NSButton()
    private let hintLabel = NSTextField(labelWithString: "")
    private let tabs = NSSegmentedControl()

    private let iconScrollView = IconScrollView(frame: .zero)
    private let keyLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let copyButton = NSButton()

    private var allItems: [IconStyle: [IconItem]] = [:]
    private var searchResults: [IconStyle: [IconItem]] = [:]
    private var fonts: [IconStyle: NSFont] = [:]
    private var loadErrors: [IconStyle: String] = [:]

    private var hasSearched = false
    private var copyNotice: String?

    private weak var configuredWindow: NSWindow?

    private var grid: IconGridView {
        iconScrollView.grid
    }

    private var currentStyle: IconStyle {
        let index = tabs.selectedSegment
        guard tabStyles.indices.contains(index) else {
               return .resizable
           }

           return tabStyles[index]
       }

    private var normalizedQuery: String {
        queryField.stringValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    override var isFlipped: Bool {
        true
    }

    override var isOpaque: Bool {
        true
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        setupControls()
        setupCallbacks()
        loadResources()
        showCurrentResults()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:)は使用しません")
    }

    // MARK: ウィンドウ

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        guard let targetWindow = window,
              configuredWindow !== targetWindow else {
            return
        }

        configuredWindow = targetWindow

        DispatchQueue.main.async { [weak self, weak targetWindow] in
            guard let self = self,
                  let targetWindow = targetWindow,
                  self.window === targetWindow else {
                return
            }

            targetWindow.title = "Fluent Search"
            targetWindow.toolbar = nil
            targetWindow.titleVisibility = .visible
            targetWindow.titlebarAppearsTransparent = false

            targetWindow.styleMask = [
                .titled,
                .closable,
                .miniaturizable
            ]

            targetWindow.collectionBehavior.remove(.fullScreenPrimary)
            targetWindow.collectionBehavior.remove(.fullScreenAuxiliary)
            targetWindow.collectionBehavior.insert(.fullScreenNone)

            targetWindow.standardWindowButton(.zoomButton)?.isEnabled = false

            let fixedSize = NSSize(width: 720, height: 512)

            var frame = targetWindow.frame
            let previousTop = frame.maxY

            frame.size = fixedSize
            frame.origin.y = previousTop - fixedSize.height

            targetWindow.setFrame(frame, display: true)
            targetWindow.minSize = fixedSize
            targetWindow.maxSize = fixedSize
            targetWindow.center()

            targetWindow.makeFirstResponder(self.queryField)
        }
    }

    // MARK: 画面構築

    private func setupControls() {
        queryField.placeholderString = "save sync 24 / ic_fluent_..."
        queryField.font = .systemFont(ofSize: 19)
        queryField.isEditable = true
        queryField.isSelectable = true
        queryField.isBezeled = true
        queryField.bezelStyle = .roundedBezel
        queryField.maximumNumberOfLines = 1
        queryField.delegate = self
        queryField.target = self
        queryField.action = #selector(runSearch(_:))

        searchButton.title = "検索"
        searchButton.bezelStyle = .rounded
        searchButton.controlSize = .large
        searchButton.font = .boldSystemFont(ofSize: 17)
        searchButton.target = self
        searchButton.action = #selector(runSearch(_:))
        searchButton.keyEquivalent = "\r"
        searchButton.isEnabled = false

        hintLabel.stringValue =
            "3文字以上で検索 ／ スペース区切りでAND検索 ／ Returnでも検索"

        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = .secondaryLabelColor

       // tabs.segmentCount = IconStyle.allCases.count
        tabs.segmentCount = tabStyles.count

        tabs.trackingMode = .selectOne
        tabs.segmentStyle = .rounded
        tabs.segmentDistribution = .fill
        tabs.font = .systemFont(ofSize: 14)
        tabs.target = self
        tabs.action = #selector(changeTab(_:))

        for (index, style) in tabStyles.enumerated() {

            tabs.setLabel(style.rawValue, forSegment: index)
        }

        tabs.selectedSegment = 0

        keyLabel.font = .monospacedSystemFont(
            ofSize: 11,
            weight: .regular
        )

        keyLabel.lineBreakMode = .byTruncatingMiddle
        keyLabel.maximumNumberOfLines = 1

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.maximumNumberOfLines = 1

        copyButton.title = "コピー"
        copyButton.bezelStyle = .rounded
        copyButton.target = self
        copyButton.action = #selector(copySelection(_:))
        copyButton.isEnabled = false

        [
            queryField,
            searchButton,
            hintLabel,
            tabs,
            iconScrollView,
            keyLabel,
            statusLabel,
            copyButton
        ].forEach {
            addSubview($0)
        }
    }

    private func setupCallbacks() {
        grid.onSelectionChanged = { [weak self] in
            guard let self = self else {
                return
            }

            self.copyNotice = nil
            self.updateFooter()
        }

        grid.onCopyFinished = { [weak self] message in
            guard let self = self else {
                return
            }

            self.copyNotice = message
            self.updateFooter()
        }
    }

    override func layout() {
        super.layout()

        let width = bounds.width
        let height = bounds.height

        guard width > 0, height > 0 else {
            return
        }

        // 入力部：90pt
        queryField.frame = NSRect(
            x: 16,
            y: 20,
            width: max(1, width - 152),
            height: 42
        )

        searchButton.frame = NSRect(
            x: width - 124,
            y: 20,
            width: 108,
            height: 42
        )

        hintLabel.frame = NSRect(
            x: 18,
            y: 67,
            width: max(1, width - 36),
            height: 16
        )

        // タブ部：48pt
        tabs.frame = NSRect(
            x: 16,
            y: 98,
            width: max(1, width - 32),
            height: 32
        )

        // 下部ステータス：50pt
        let footerY = max(138, height - 50)

        iconScrollView.frame = NSRect(
            x: 0,
            y: 138,
            width: width,
            height: max(1, footerY - 138)
        )

        keyLabel.frame = NSRect(
            x: 12,
            y: footerY + 5,
            width: max(1, width - 130),
            height: 18
        )

        statusLabel.frame = NSRect(
            x: 12,
            y: footerY + 27,
            width: max(1, width - 130),
            height: 17
        )

        copyButton.frame = NSRect(
            x: width - 108,
            y: footerY + 10,
            width: 96,
            height: 30
        )

        iconScrollView.resizeDocument()
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.fill()

        NSColor.separatorColor.setFill()

        for y in [
            CGFloat(90),
            CGFloat(138),
            max(CGFloat(138), bounds.height - 50)
        ] {
            NSRect(
                x: 0,
                y: y,
                width: bounds.width,
                height: 1
            ).fill()
        }
    }

    // MARK: リソース読み込み

    private func compareIconItemsByKey(
        _ lhs: IconItem,
        _ rhs: IconItem
    ) -> Bool {
        lhs.key < rhs.key
    }

    private func loadResources() {
        for style in IconStyle.allCases {
            allItems[style] = []
            searchResults[style] = []
            fonts[style] = resolveFont(for: style)

            // Resources/jsonを優先。
            // Xcodeのコピー設定で直下に置かれた場合にも対応します。
            let url = Bundle.main.url(
                forResource: style.resourceName,
                withExtension: "json",
                subdirectory: "json"
            ) ?? Bundle.main.url(
                forResource: style.resourceName,
                withExtension: "json"
            )

            guard let url = url else {
                let message =
                    "\(style.resourceName).json が見つかりません"

                loadErrors[style] = message
                print("[Fluent Search] \(message)")
                continue
            }

            do {
                let data = try Data(contentsOf: url)

                let mapping = try decodeMapping(
                    from: data,
                    for: style
                )

                var parsedItems: [IconItem] = []

                for (key, value) in mapping {
                    if let item = IconItem(
                        key: key,
                        codePoint: value
                    ) {
                        parsedItems.append(item)
                    }
                }

                parsedItems.sort(by: compareIconItemsByKey)

                allItems[style] = parsedItems

                if parsedItems.count != mapping.count {
                    print(
                        "[Fluent Search] \(style.rawValue): " +
                        "無効なUnicode値を" +
                        "\(mapping.count - parsedItems.count)件除外"
                    )
                }
            } catch {
                let message =
                    "\(style.resourceName).json 読み込み失敗: " +
                    error.localizedDescription

                loadErrors[style] = message
                print("[Fluent Search] \(message)")
            }
        }
    }

    private func decodeMapping(
        from data: Data,
        for style: IconStyle
    ) throws -> [String: UInt32] {
        // 既存4タブは従来どおり、数値のJSONを読み込みます。
        guard style.usesHexCodepoint else {
            return try JSONDecoder().decode(
                [String: UInt32].self,
                from: data
            )
        }

        // 追加2タブは、16進文字列のJSONを読み込みます。
        let hexMapping = try JSONDecoder().decode(
            [String: String].self,
            from: data
        )

        var mapping: [String: UInt32] = [:]
        mapping.reserveCapacity(hexMapping.count)

        var invalidCount = 0

        for (key, value) in hexMapping {
            var hex = value.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            // E700 / e700 / 0xE700 / 0XE700 に対応。
            if hex.lowercased().hasPrefix("0x") {
                hex = String(hex.dropFirst(2))
            }

            guard let codePoint = UInt32(hex, radix: 16) else {
                invalidCount += 1

                print(
                    "[Fluent Search] \(style.rawValue): " +
                    "無効な16進値 \(key) = \(value)"
                )

                continue
            }

            mapping[key] = codePoint
        }

        if invalidCount > 0 {
            print(
                "[Fluent Search] \(style.rawValue): " +
                "無効な16進値を\(invalidCount)件除外"
            )
        }

        return mapping
    }

    private func resolveFont(for style: IconStyle) -> NSFont? {
        let candidates = style.fontCandidates

        // PostScript名・ファミリー名など、候補を順番に試します。
        for name in candidates {
            if let font = NSFont(name: name, size: 36) {
                return font
            }
        }

        func normalizedName(_ value: String) -> String {
            let characters = value.lowercased().filter { character in
                character.isLetter || character.isNumber
            }

            return String(characters)
        }

        let expectedNames = Set(
            candidates.map { normalizedName($0) }
        )

        let manager = NSFontManager.shared

        // 空白やハイフンの違いを吸収します。
        for name in manager.availableFonts {
            guard expectedNames.contains(normalizedName(name)) else {
                continue
            }

            if let font = NSFont(name: name, size: 36) {
                return font
            }
        }

        // ファミリー名とPostScript名が異なる場合。
        for family in manager.availableFontFamilies {
            guard expectedNames.contains(normalizedName(family)),
                  let members = manager.availableMembers(
                    ofFontFamily: family
                  ) else {
                continue
            }

            for member in members {
                guard let postScriptName = member.first as? String else {
                    continue
                }

                if let font = NSFont(
                    name: postScriptName,
                    size: 36
                ) {
                    return font
                }
            }
        }

        print(
            "[Fluent Search] フォント未検出: " +
            "\(style.rawValue) / \(candidates.joined(separator: ", "))"
        )

        return nil
    }

    // MARK: 検索

    func controlTextDidChange(_ notification: Notification) {
        searchButton.isEnabled = normalizedQuery.count > 2
    }

    @objc private func runSearch(_ sender: Any?) {
        let query = normalizedQuery

        guard query.count > 2 else {
            return
        }

        let words = query
            .split { character in
                character.isWhitespace
            }
            .map { word in
                String(word)
            }

        hasSearched = true
        copyNotice = nil

        // 全スタイルの結果をここで作り、
        // タブ切り替えでは再検索しません。
        for style in IconStyle.allCases {
            let source = allItems[style] ?? []

            if let exact = source.first(where: {
                $0.searchKey == query
            }) {
                searchResults[style] = [exact]
            } else {
                searchResults[style] = source.filter { item in
                    words.allSatisfy { word in
                        item.searchKey.contains(word)
                    }
                }
            }
        }

        showCurrentResults()
        window?.makeFirstResponder(grid)
    }

    @objc private func changeTab(_ sender: Any?) {
        showCurrentResults()
        window?.makeFirstResponder(grid)
    }

    private func showCurrentResults() {
        let style = currentStyle
        let items = searchResults[style] ?? []

        copyNotice = nil

        grid.setContents(
            items: items,
            font: fonts[style],
            showNoMatch: hasSearched && loadErrors[style] == nil
        )

        iconScrollView.resizeDocument()
        iconScrollView.contentView.scroll(to: .zero)

        iconScrollView.reflectScrolledClipView(
            iconScrollView.contentView
        )

        updateFooter()
    }

    // MARK: コピー・状態表示

    @objc private func copySelection(_ sender: Any?) {
        window?.makeFirstResponder(grid)
        grid.copy(sender)
    }

    private func updateFooter() {
        let style = currentStyle
        let selected = grid.selectedItems

        copyButton.isEnabled = !selected.isEmpty

        if let first = selected.first {
            let unicode = String(
                format: "U+%04X",
                first.codePoint
            )

            let additional = selected.count > 1
                ? " ＋\(selected.count - 1)件"
                : ""

            keyLabel.stringValue =
                "\(first.key)  \(unicode)\(additional)"

            keyLabel.toolTip = keyLabel.stringValue
        } else {
            keyLabel.stringValue = hasSearched
                ? "アイコンをクリックして選択"
                : "検索結果のアイコンを選択すると、ここにキー名を表示します"

            keyLabel.toolTip = nil
        }

        let message: String

        if let notice = copyNotice {
            message = notice
        } else if let error = loadErrors[style] {
            message = error
        } else if !hasSearched {
            let count = allItems[style]?.count ?? 0
            message = "\(style.rawValue)：\(count)件読み込み済み"
        } else {
            let count = searchResults[style]?.count ?? 0

            let fontName = fonts[style]?.fontName
                ?? "フォント未検出（?表示）"

            message =
                "\(style.rawValue)：\(count)件 ／ " +
                "選択 \(selected.count)件 ／ \(fontName)"
        }

        statusLabel.stringValue = message
        statusLabel.toolTip = message
    }
}

// MARK: - 縦スクロール専用

private final class IconScrollView: NSScrollView {
    let grid = IconGridView(frame: .zero)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        borderType = .noBorder
        drawsBackground = true
        backgroundColor = .textBackgroundColor

        hasVerticalScroller = true
        hasHorizontalScroller = false
        autohidesScrollers = true

        horizontalScrollElasticity = .none
        verticalScrollElasticity = .allowed

        documentView = grid
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:)は使用しません")
    }

    override func layout() {
        super.layout()
        resizeDocument()
    }

    func resizeDocument() {
        let availableWidth = max(1, contentSize.width)

        let columns = max(
            1,
            Int(
                max(0, availableWidth - grid.inset * 2)
                / grid.cellSize
            )
        )

        let rows = max(
            1,
            (grid.items.count + columns - 1) / columns
        )

        let documentHeight = max(
            contentSize.height,
            CGFloat(rows) * grid.cellSize + grid.inset * 2
        )

        let newSize = NSSize(
            width: availableWidth,
            height: documentHeight
        )

        if grid.columns != columns {
            grid.columns = columns
            grid.needsDisplay = true
        }

        if grid.frame.size != newSize {
            grid.setFrameSize(newSize)
            grid.needsDisplay = true
        }
    }
}

// MARK: - アイコングリッド

private final class IconGridView: NSView, NSMenuItemValidation {
    let cellSize: CGFloat = 64
    let inset: CGFloat = 8

    var columns = 1

    private(set) var items: [IconItem] = []

    var onSelectionChanged: (() -> Void)?
    var onCopyFinished: ((String) -> Void)?

    private var iconFont: NSFont?
    private var showNoMatch = false

    private var selectedIndexes = IndexSet()
    private var anchorIndex: Int?
    private var focusedIndex: Int?
    private var dragAnchor: Int?

    var selectedItems: [IconItem] {
        selectedIndexes.compactMap { index in
            guard items.indices.contains(index) else {
                return nil
            }

            return items[index]
        }
    }

    override var isFlipped: Bool {
        true
    }

    override var isOpaque: Bool {
        true
    }

    override var acceptsFirstResponder: Bool {
        true
    }

    func setContents(
        items: [IconItem],
        font: NSFont?,
        showNoMatch: Bool
    ) {
        self.items = items
        self.iconFont = font
        self.showNoMatch = showNoMatch

        dragAnchor = nil

        // 結果があれば先頭を選択。
        // 完全一致なら、検索直後にCommand+Cできます。
        if items.isEmpty {
            selectedIndexes = IndexSet()
            anchorIndex = nil
            focusedIndex = nil
        } else {
            selectedIndexes = IndexSet(integer: 0)
            anchorIndex = 0
            focusedIndex = 0
        }

        notifySelectionChanged()
    }

    // MARK: 描画

    private var leftInset: CGFloat {
        max(
            inset,
            (bounds.width - CGFloat(columns) * cellSize) / 2
        )
    }

    private func cellRect(at index: Int) -> NSRect {
        let row = index / columns
        let column = index % columns

        return NSRect(
            x: leftInset + CGFloat(column) * cellSize,
            y: inset + CGFloat(row) * cellSize,
            width: cellSize,
            height: cellSize
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        dirtyRect.fill()

        guard !items.isEmpty else {
            if showNoMatch {
                let text = NSAttributedString(
                    string: "〓",
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 36),
                        .foregroundColor: NSColor.labelColor
                    ]
                )

                text.draw(at: NSPoint(x: 24, y: 20))
            }

            return
        }

        let rowCount = (items.count + columns - 1) / columns

        let firstRow = max(
            0,
            Int(floor((dirtyRect.minY - inset) / cellSize))
        )

        let lastRow = min(
            rowCount - 1,
            max(
                0,
                Int(floor((dirtyRect.maxY - inset) / cellSize))
            )
        )

        guard firstRow <= lastRow else {
            return
        }

        let displayFont = iconFont
            ?? NSFont.systemFont(ofSize: 36)

        // 画面内にある行だけを描画します。
        for row in firstRow...lastRow {
            for column in 0..<columns {
                let index = row * columns + column

                guard items.indices.contains(index) else {
                    continue
                }

                let rect = cellRect(at: index)

                guard rect.intersects(dirtyRect) else {
                    continue
                }

                let isSelected = selectedIndexes.contains(index)

                NSColor.separatorColor
                    .withAlphaComponent(0.45)
                    .setStroke()

                let border = NSBezierPath(
                    rect: rect.insetBy(dx: 0.5, dy: 0.5)
                )

                border.lineWidth = 0.5
                border.stroke()

                if isSelected {
                    NSColor.selectedContentBackgroundColor.setFill()

                    NSBezierPath(
                        roundedRect: rect.insetBy(dx: 4, dy: 4),
                        xRadius: 6,
                        yRadius: 6
                    ).fill()
                }

                let character = iconFont == nil
                    ? "?"
                    : items[index].character

                let text = NSAttributedString(
                    string: character,
                    attributes: [
                        .font: displayFont,
                        .foregroundColor: isSelected
                            ? NSColor.selectedTextColor
                            : NSColor.labelColor
                    ]
                )

                let size = text.size()

                text.draw(
                    at: NSPoint(
                        x: rect.midX - size.width / 2,
                        y: rect.midY - size.height / 2
                    )
                )
            }
        }
    }

    // MARK: マウス選択

    private func itemIndex(at point: NSPoint) -> Int? {
        let x = point.x - leftInset
        let y = point.y - inset

        guard x >= 0,
              y >= 0,
              x < CGFloat(columns) * cellSize else {
            return nil
        }

        let column = Int(x / cellSize)
        let row = Int(y / cellSize)
        let index = row * columns + column

        return items.indices.contains(index) ? index : nil
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)

        let point = convert(event.locationInWindow, from: nil)

        guard let index = itemIndex(at: point) else {
            selectedIndexes = IndexSet()
            anchorIndex = nil
            focusedIndex = nil
            dragAnchor = nil

            notifySelectionChanged()
            return
        }

        if event.modifierFlags.contains(.command) {
            if selectedIndexes.contains(index) {
                selectedIndexes.remove(index)
            } else {
                selectedIndexes.insert(index)
            }

            anchorIndex = index
            dragAnchor = nil
        } else if event.modifierFlags.contains(.shift) {
            let anchor = anchorIndex ?? index

            selectRange(from: anchor, to: index)
            dragAnchor = anchor
        } else {
            selectedIndexes = IndexSet(integer: index)
            anchorIndex = index
            dragAnchor = index
        }

        focusedIndex = index
        notifySelectionChanged()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let anchor = dragAnchor else {
            return
        }

        _ = autoscroll(with: event)

        let point = convert(event.locationInWindow, from: nil)

        guard let index = itemIndex(at: point) else {
            return
        }

        selectRange(from: anchor, to: index)
        focusedIndex = index
        notifySelectionChanged()
    }

    override func mouseUp(with event: NSEvent) {
        dragAnchor = nil
    }

    private func selectRange(from start: Int, to end: Int) {
        let lower = min(start, end)
        let upper = max(start, end)

        selectedIndexes = IndexSet(
            integersIn: lower..<(upper + 1)
        )
    }

    private func notifySelectionChanged() {
        needsDisplay = true
        onSelectionChanged?()
    }

    // MARK: キーボード

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // 入力欄でのCommand+CやCommand+Aを奪わないようにします。
        guard window?.firstResponder === self else {
            return super.performKeyEquivalent(with: event)
        }

        let modifiers = event.modifierFlags.intersection([
            .command,
            .shift,
            .option,
            .control
        ])

        guard modifiers == .command else {
            return super.performKeyEquivalent(with: event)
        }

        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c":
            copy(nil)
            return true

        case "a":
            selectAll(nil)
            return true

        default:
            return super.performKeyEquivalent(with: event)
        }
    }

    override func keyDown(with event: NSEvent) {
        guard !event.modifierFlags.contains(.command) else {
            super.keyDown(with: event)
            return
        }

        let offset: Int

        switch event.keyCode {
        case 123:
            offset = -1

        case 124:
            offset = 1

        case 125:
            offset = columns

        case 126:
            offset = -columns

        default:
            super.keyDown(with: event)
            return
        }

        guard !items.isEmpty else {
            return
        }

        let current = focusedIndex ?? 0

        let next = min(
            max(0, current + offset),
            items.count - 1
        )

        if event.modifierFlags.contains(.shift) {
            let anchor = anchorIndex ?? current

            anchorIndex = anchor
            selectRange(from: anchor, to: next)
        } else {
            selectedIndexes = IndexSet(integer: next)
            anchorIndex = next
        }

        focusedIndex = next
        notifySelectionChanged()

        _ = scrollToVisible(cellRect(at: next))
    }

    @objc override func selectAll(_ sender: Any?) {
        selectedIndexes = IndexSet(integersIn: 0..<items.count)
        anchorIndex = items.isEmpty ? nil : 0
        focusedIndex = items.isEmpty ? nil : items.count - 1

        notifySelectionChanged()
    }

    // MARK: RTFコピー

    @objc func copy(_ sender: Any?) {
        let chosen = selectedItems

        guard !chosen.isEmpty else {
            NSSound.beep()
            return
        }

        // マス目やキー名は含めず、文字だけを連結します。
        // コピー順は表示順、つまりキー名の昇順です。
        let plainText = chosen.map {
            $0.character
        }
        .joined()

        let copyFont = iconFont
            ?? NSFont.systemFont(ofSize: 36)

        let attributedText = NSAttributedString(
            string: plainText,
            attributes: [
                .font: copyFont,
                // ダークモードでも貼り付け文字が白にならないよう固定。
                .foregroundColor: NSColor.black
            ]
        )

        do {
            let rtfData = try attributedText.data(
                from: NSRange(
                    location: 0,
                    length: attributedText.length
                ),
                documentAttributes: [
                    .documentType: NSAttributedString.DocumentType.rtf
                ]
            )

            // コピーするたびに新しいPasteboardItemを作ります。
            let pasteboardItem = NSPasteboardItem()

            let rtfOK = pasteboardItem.setData(
                rtfData,
                forType: .rtf
            )

            let textOK = pasteboardItem.setString(
                plainText,
                forType: .string
            )

            guard rtfOK && textOK else {
                onCopyFinished?(
                    "クリップボード用データの作成に失敗しました"
                )

                NSSound.beep()
                return
            }

            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()

            if pasteboard.writeObjects([pasteboardItem]) {
                onCopyFinished?(
                    "\(chosen.count)文字をRTFでコピーしました ／ " +
                    "\(copyFont.fontName) 36pt"
                )
            } else {
                onCopyFinished?(
                    "クリップボードへの書き込みに失敗しました"
                )

                NSSound.beep()
            }
        } catch {
            onCopyFinished?(
                "RTF生成に失敗しました: \(error.localizedDescription)"
            )

            NSSound.beep()
        }
    }

    // 標準の「編集 → コピー」「すべてを選択」に対応。
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(copy(_:)) {
            return !selectedIndexes.isEmpty
        }

        if menuItem.action == #selector(selectAll(_:)) {
            return !items.isEmpty
        }

        return true
    }
}
