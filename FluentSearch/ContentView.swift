import SwiftUI
import AppKit

// Fluent Search
// RAKUTEN AI と一緒に作りました。
// アイデアとサジェスト辞書に、AIの実装サポートを添えて。
// MARK: - SwiftUIの入口

@MainActor
struct ContentView: View {
    var body: some View {
        FluentPanel()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@MainActor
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
    case segoeFluent = "Segoe Fluent"

    var resourceName: String {
        switch self {
        case .resizable:
            return "FluentSystemIcons-Resizable"
        case .regular:
            return "FluentSystemIcons-Regular"
        case .filled:
            return "FluentSystemIcons-Filled"
        case .light:
            return "FluentSystemIcons-Light"
        case .segoeFluent:
            return "SegoeFluentIcons"
        }
    }

    var resourceCandidates: [String] {
        switch self {
        case .segoeFluent:
            return [
                "SegoeFluentIcons",
                "Segoe Fluent Icons"
            ]
        default:
            return [resourceName]
        }
    }

    var fontCandidates: [String] {
        switch self {
        case .segoeFluent:
            return [
                "SegoeFluentIcons",
                "Segoe Fluent Icons",
                "SegoeFluentIcons-Regular",
                "Segoe Fluent Icons Regular"
            ]
        default:
            return [
                resourceName,
                "\(resourceName)-Regular",
                "\(resourceName) Regular"
            ]
        }
    }
}

private struct IconItem {
    let key: String
    let searchKey: String
    let searchText: String
    let codePoint: UInt32
    let character: String

    init?(key: String, codePoint: UInt32) {
        guard let scalar = UnicodeScalar(codePoint) else {
            return nil
        }

        let lowerKey = key.lowercased()

        let separatedKey = key
            .replacingOccurrences(
                of: "(?<=[A-Z])(?=[A-Z][a-z])",
                with: " ",
                options: .regularExpression
            )
            .replacingOccurrences(
                of: "(?<=[a-z0-9])(?=[A-Z])",
                with: " ",
                options: .regularExpression
            )
            .replacingOccurrences(
                of: "[-_]+",
                with: " ",
                options: .regularExpression
            )
            .lowercased()

        let compactKey = separatedKey
            .replacingOccurrences(of: " ", with: "")

        self.key = key
        self.searchKey = lowerKey
        self.searchText = [
            lowerKey,
            separatedKey,
            compactKey
        ].joined(separator: " ")

        self.codePoint = codePoint
        self.character = String(scalar)
    }
}

private struct SuggestionWord {
    let text: String
    let searchText: String
}

// MARK: - メイン画面

@MainActor
private final class FluentPanelView: NSView, NSTextFieldDelegate {
    private let minimumQueryLength = 2
    private let maximumSuggestionCount = 8

    private let queryField = NSTextField()
    private let searchButton = NSButton()
    private let hintLabel = NSTextField(labelWithString: "")
    private let tabs = NSSegmentedControl()

    private let iconScrollView = IconScrollView(frame: .zero)

    private let keyLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let copyButton = NSButton()

    private let suggestionList = SuggestionListView(frame: .zero)

    private var allItems: [IconStyle: [IconItem]] = [:]
    private var searchResults: [IconStyle: [IconItem]] = [:]
    private var fonts: [IconStyle: NSFont] = [:]
    private var loadErrors: [IconStyle: String] = [:]

    private var suggestionWords: [SuggestionWord] = []
    private var suggestionSourceText: String?
    private var isApplyingSuggestion = false

    private var hasSearched = false
    private var copyNotice: String?

    private weak var configuredWindow: NSWindow?

    private var grid: IconGridView {
        iconScrollView.grid
    }

    private var currentStyle: IconStyle {
        let index = tabs.selectedSegment

        guard IconStyle.allCases.indices.contains(index) else {
            return .resizable
        }

        return IconStyle.allCases[index]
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

        wantsLayer = true

        setupControls()
        setupCallbacks()
        loadResources()
        loadSuggestions()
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

        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  let targetWindow = self.window,
                  self.configuredWindow === targetWindow else {
                return
            }

            self.configureWindow(targetWindow)
        }
    }

    private func configureWindow(_ targetWindow: NSWindow) {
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

        targetWindow.makeFirstResponder(queryField)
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
        queryField.cell?.sendsActionOnEndEditing = false

        searchButton.title = "検索"
        searchButton.bezelStyle = .rounded
        searchButton.controlSize = .large
        searchButton.font = .boldSystemFont(ofSize: 17)
        searchButton.target = self
        searchButton.action = #selector(runSearch(_:))
        searchButton.keyEquivalent = "\r"
        searchButton.isEnabled = false

        hintLabel.stringValue =
            "2文字以上で検索 ／ スペース区切りでAND検索 ／ Returnでも検索"
        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = .secondaryLabelColor

        tabs.segmentCount = IconStyle.allCases.count
        tabs.trackingMode = .selectOne
        tabs.segmentStyle = .rounded
        tabs.segmentDistribution = .fill
        tabs.font = .systemFont(ofSize: 14)
        tabs.target = self
        tabs.action = #selector(changeTab(_:))

        for (index, style) in IconStyle.allCases.enumerated() {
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

        let controls: [NSView] = [
            queryField,
            searchButton,
            hintLabel,
            tabs,
            iconScrollView,
            keyLabel,
            statusLabel,
            copyButton
        ]

        controls.forEach {
            addSubview($0)
        }

        suggestionList.isHidden = true

        addSubview(
            suggestionList,
            positioned: .above,
            relativeTo: nil
        )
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

        suggestionList.onChoose = { [weak self] word in
            self?.applySuggestion(word)
        }
    }

    override func layout() {
        super.layout()

        let width = bounds.width
        let height = bounds.height

        guard width > 0, height > 0 else {
            return
        }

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

        tabs.frame = NSRect(
            x: 16,
            y: 98,
            width: max(1, width - 32),
            height: 32
        )

        let footerY = max(138, height - 50)

        iconScrollView.frame = NSRect(
            x: 0,
            y: 138,
            width: width,
            height: max(1, footerY - 138)
        )

        keyLabel.frame = NSRect(
            x: 14,
            y: footerY + 5,
            width: max(1, width - 130),
            height: 18
        )

        statusLabel.frame = NSRect(
            x: 14,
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
        positionSuggestionList()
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

    private func bundledJSONURL(names: [String]) -> URL? {
        for name in names {
            if let url = Bundle.main.url(
                forResource: name,
                withExtension: "json",
                subdirectory: "json"
            ) {
                return url
            }

            if let url = Bundle.main.url(
                forResource: name,
                withExtension: "json",
                subdirectory: "Resources/json"
            ) {
                return url
            }

            if let url = Bundle.main.url(
                forResource: name,
                withExtension: "json"
            ) {
                return url
            }
        }

        return nil
    }

    private func resourceURL(for style: IconStyle) -> URL? {
        bundledJSONURL(names: style.resourceCandidates)
    }

    private func loadResources() {
        for style in IconStyle.allCases {
            allItems[style] = []
            searchResults[style] = []
            fonts[style] = resolveFont(for: style)

            guard let url = resourceURL(for: style) else {
                let message =
                    "\(style.resourceName).json が見つかりません"

                loadErrors[style] = message
                print("[Fluent Search] \(message)")
                continue
            }

            do {
                let data = try Data(contentsOf: url)

                let decoder = JSONDecoder()
                let mapping: [String: UInt32]

                if let numericMapping = try? decoder.decode(
                    [String: UInt32].self,
                    from: data
                ) {
                    // Fluent System Icons：数値形式
                    mapping = numericMapping
                } else {
                    // Segoe Fluent Icons：16進数の文字列形式
                    let hexMapping = try decoder.decode(
                        [String: String].self,
                        from: data
                    )

                    mapping = try hexMapping.mapValues { value in
                        guard let codePoint = UInt32(value, radix: 16) else {
                            throw DecodingError.dataCorrupted(
                                .init(
                                    codingPath: [],
                                    debugDescription: "不正な16進数です: \(value)"
                                )
                            )
                        }
                        return codePoint
                    }
                }

                var parsedItems: [IconItem] = []
                parsedItems.reserveCapacity(mapping.count)

                for (key, value) in mapping {
                    if let item = IconItem(
                        key: key,
                        codePoint: value
                    ) {
                        parsedItems.append(item)
                    }
                }

                parsedItems.sort {
                    $0.key < $1.key
                }

                allItems[style] = parsedItems

                if parsedItems.count != mapping.count {
                    let excludedCount =
                        mapping.count - parsedItems.count

                    print(
                        "[Fluent Search] \(style.rawValue): " +
                        "無効なUnicode値を\(excludedCount)件除外"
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

    private func normalizedFontName(_ value: String) -> String {
        let filtered = value.lowercased().filter {
            $0.isLetter || $0.isNumber
        }

        return String(filtered)
    }

    private func resolveFont(for style: IconStyle) -> NSFont? {
        for name in style.fontCandidates {
            if let font = NSFont(name: name, size: 36) {
                return font
            }
        }

        let expectedNames = Set(
            style.fontCandidates.map {
                normalizedFontName($0)
            }
        )

        let manager = NSFontManager.shared

        for name in manager.availableFonts {
            guard expectedNames.contains(
                normalizedFontName(name)
            ) else {
                continue
            }

            if let font = NSFont(name: name, size: 36) {
                return font
            }
        }

        for family in manager.availableFontFamilies {
            guard expectedNames.contains(
                normalizedFontName(family)
            ),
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
            style.resourceName
        )

        return nil
    }

    // MARK: サジェスト読み込み

    private func loadSuggestions() {
        suggestionWords = []

        guard let url = bundledJSONURL(
            names: ["suggestion"]
        ) else {
            print(
                "[Fluent Search] suggestion.json が見つかりません。" +
                "サジェストなしで動作します。"
            )
            return
        }

        do {
            let data = try Data(contentsOf: url)

            let source = try JSONDecoder().decode(
                [String].self,
                from: data
            )

            var seen = Set<String>()
            var words: [SuggestionWord] = []
            words.reserveCapacity(source.count)

            for value in source {
                let text = value.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

                guard !text.isEmpty else {
                    continue
                }

                let searchText = text.lowercased()

                guard seen.insert(searchText).inserted else {
                    continue
                }

                words.append(
                    SuggestionWord(
                        text: text,
                        searchText: searchText
                    )
                )
            }

            words.sort {
                $0.searchText < $1.searchText
            }

            suggestionWords = words

            print(
                "[Fluent Search] サジェスト: " +
                "\(words.count)件読み込み済み"
            )
        } catch {
            print(
                "[Fluent Search] suggestion.json 読み込み失敗: " +
                error.localizedDescription
            )
        }
    }

    // MARK: サジェスト表示

    private func trailingWordRange(
        in text: String
    ) -> Range<String.Index>? {
        guard let lastCharacter = text.last,
              !lastCharacter.isWhitespace else {
            return nil
        }

        let start: String.Index

        if let separator = text.lastIndex(
            where: { $0.isWhitespace }
        ) {
            start = text.index(after: separator)
        } else {
            start = text.startIndex
        }

        return start..<text.endIndex
    }

    private func matchingSuggestions(
        for word: String
    ) -> [String] {
        let query = word.lowercased()

        var matches: [String] = []
        matches.reserveCapacity(maximumSuggestionCount)

        // 先頭一致を優先します。
        for candidate in suggestionWords {
            guard candidate.searchText.hasPrefix(query) else {
                continue
            }

            matches.append(candidate.text)

            if matches.count == maximumSuggestionCount {
                return matches
            }
        }

        // 残りの枠に部分一致を追加します。
        for candidate in suggestionWords {
            guard !candidate.searchText.hasPrefix(query),
                  candidate.searchText.contains(query) else {
                continue
            }

            matches.append(candidate.text)

            if matches.count == maximumSuggestionCount {
                break
            }
        }

        return matches
    }

    private func updateSuggestions() {
        guard !isApplyingSuggestion,
              !suggestionWords.isEmpty,
              let editor = queryField.currentEditor() as? NSTextView,
              !editor.hasMarkedText() else {
            hideSuggestions()
            return
        }

        let input = queryField.stringValue

        guard let range = trailingWordRange(in: input) else {
            hideSuggestions()
            return
        }

        let word = String(input[range])

        guard word.count >= minimumQueryLength else {
            hideSuggestions()
            return
        }

        let matches = matchingSuggestions(for: word)

        guard !matches.isEmpty else {
            hideSuggestions()
            return
        }

        suggestionSourceText = input
        suggestionList.setSuggestions(matches)

        positionSuggestionList()
        suggestionList.isHidden = false
    }

    private func positionSuggestionList() {
        suggestionList.frame = NSRect(
            x: queryField.frame.minX,
            y: queryField.frame.maxY + 4,
            width: queryField.frame.width,
            height: suggestionList.preferredHeight
        )
    }

    private func hideSuggestions() {
        suggestionList.isHidden = true
        suggestionSourceText = nil
    }

    private func applySuggestion(_ word: String) {
        let input = queryField.stringValue

        guard input == suggestionSourceText,
              let range = trailingWordRange(in: input),
              let editor = queryField.currentEditor() as? NSTextView,
              !editor.hasMarkedText() else {
            hideSuggestions()
            return
        }

        let replacementRange = NSRange(range, in: input)

        isApplyingSuggestion = true

        defer {
            isApplyingSuggestion = false
        }

        hideSuggestions()

        // 入力中の末尾単語だけを置き換えます。
        editor.insertText(
            word,
            replacementRange: replacementRange
        )

        let insertionLocation =
            replacementRange.location + (word as NSString).length

        editor.setSelectedRange(
            NSRange(
                location: insertionLocation,
                length: 0
            )
        )

        updateSearchButtonState()
        runSearch(nil)
    }

    // MARK: テキスト入力

    private func updateSearchButtonState() {
        searchButton.isEnabled =
            normalizedQuery.count >= minimumQueryLength
    }

    func controlTextDidBeginEditing(_ notification: Notification) {
        updateSearchButtonState()
        updateSuggestions()
    }

    func controlTextDidChange(_ notification: Notification) {
        updateSearchButtonState()

        guard !isApplyingSuggestion else {
            return
        }

        updateSuggestions()
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        hideSuggestions()
    }

    func control(
        _ control: NSControl,
        textView: NSTextView,
        doCommandBy commandSelector: Selector
    ) -> Bool {
        guard control === queryField,
              !textView.hasMarkedText() else {
            return false
        }

        if commandSelector == #selector(NSResponder.cancelOperation(_:)),
           !suggestionList.isHidden {
            hideSuggestions()
            return true
        }

        return false
    }

    // MARK: 検索

    @objc private func runSearch(_ sender: Any?) {
        let query = normalizedQuery

        guard query.count >= minimumQueryLength else {
            return
        }

        if let editor = queryField.currentEditor() as? NSTextView,
           editor.hasMarkedText() {
            return
        }

        hideSuggestions()

        let words = query
            .split(whereSeparator: { $0.isWhitespace })
            .map { String($0) }

        hasSearched = true
        copyNotice = nil

        for style in IconStyle.allCases {
            let source = allItems[style] ?? []

            searchResults[style] = source.filter { item in
                words.allSatisfy { word in
                    item.searchText.contains(word)
                }
            }
        }

        showCurrentResults()
        window?.makeFirstResponder(grid)
    }

    @objc private func changeTab(_ sender: Any?) {
        hideSuggestions()
        showCurrentResults()
        window?.makeFirstResponder(grid)
    }

    private func showCurrentResults() {
        let style = currentStyle
        let items = searchResults[style] ?? []

        print("TAB:", style.rawValue)
        print("ALL :", allItems[style]?.count ?? -1)
        print("HIT :", searchResults[style]?.count ?? -1)
        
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
        hideSuggestions()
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

            let fontNotice = fonts[style] == nil
                ? " ／ フォント未検出"
                : ""

            message =
                "\(style.rawValue)：\(count)件読み込み済み" +
                fontNotice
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

// MARK: - サジェスト候補一覧

@MainActor
private final class SuggestionListView: NSView {
    private let rowHeight: CGFloat = 26
    private let padding: CGFloat = 4

    private var words: [String] = []
    private var buttons: [NSButton] = []

    var onChoose: ((String) -> Void)?

    var preferredHeight: CGFloat {
        guard !words.isEmpty else {
            return 0
        }

        return padding * 2 + CGFloat(words.count) * rowHeight
    }

    override var isFlipped: Bool {
        true
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:)は使用しません")
    }

    func setSuggestions(_ values: [String]) {
        words = values

        for button in buttons {
            button.removeFromSuperview()
        }

        buttons.removeAll(keepingCapacity: true)

        for (index, word) in values.enumerated() {
            let button = NSButton(
                title: word,
                target: self,
                action: #selector(chooseSuggestion(_:))
            )

            button.tag = index
            button.font = .systemFont(ofSize: 13)
            button.alignment = .left
            button.isBordered = false
            button.setButtonType(.momentaryPushIn)

            // 候補クリックで検索欄のフォーカスを奪いません。
            button.refusesFirstResponder = true

            button.cell?.lineBreakMode = .byTruncatingTail
            button.toolTip = word

            addSubview(button)
            buttons.append(button)
        }

        needsLayout = true
        needsDisplay = true
    }

    override func layout() {
        super.layout()

        for (index, button) in buttons.enumerated() {
            button.frame = NSRect(
                x: 8,
                y: padding + CGFloat(index) * rowHeight,
                width: max(1, bounds.width - 16),
                height: rowHeight
            )
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)

        let background = NSBezierPath(
            roundedRect: rect,
            xRadius: 7,
            yRadius: 7
        )

        NSColor.controlBackgroundColor.setFill()
        background.fill()

        NSColor.separatorColor.setStroke()
        background.lineWidth = 1
        background.stroke()
    }

    @objc private func chooseSuggestion(_ sender: NSButton) {
        let index = sender.tag

        guard words.indices.contains(index) else {
            return
        }

        let word = words[index]
        onChoose?(word)
    }
}

// MARK: - 縦スクロール専用

@MainActor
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
        grid.resizeToFitViewport(contentView.bounds.size)
    }
}

// MARK: - アイコングリッド

@MainActor
private final class IconGridView: NSView, NSMenuItemValidation {
    private let cellSize: CGFloat = 64
    private let inset: CGFloat = 16

    private var columns = 1
    private var items: [IconItem] = []

    private var iconFont: NSFont?
    private var showNoMatch = false

    private var selectedIndexes = IndexSet()
    private var anchorIndex: Int?
    private var focusedIndex: Int?
    private var dragAnchor: Int?

    var onSelectionChanged: (() -> Void)?
    var onCopyFinished: ((String) -> Void)?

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

    func resizeToFitViewport(_ viewport: NSSize) {
        let width = max(1, viewport.width)

        let newColumns = max(
            1,
            Int(max(0, width - inset * 2) / cellSize)
        )

        let rowCount =
            (items.count + newColumns - 1) / newColumns

        let height = max(
            max(1, viewport.height),
            inset * 2 + CGFloat(rowCount) * cellSize
        )

        let newSize = NSSize(
            width: width,
            height: height
        )

        let columnsChanged = columns != newColumns
        columns = newColumns

        if frame.size != newSize {
            setFrameSize(newSize)
            needsDisplay = true
        } else if columnsChanged {
            needsDisplay = true
        }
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

        let rowCount =
            (items.count + columns - 1) / columns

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

        return items.indices.contains(index)
            ? index
            : nil
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)

        let point = convert(
            event.locationInWindow,
            from: nil
        )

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

            anchorIndex = anchor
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

        let point = convert(
            event.locationInWindow,
            from: nil
        )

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

    override func performKeyEquivalent(
        with event: NSEvent
    ) -> Bool {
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
        selectedIndexes = IndexSet(
            integersIn: 0..<items.count
        )

        anchorIndex = items.isEmpty ? nil : 0
        focusedIndex = items.isEmpty
            ? nil
            : items.count - 1

        notifySelectionChanged()
    }

    // MARK: RTFコピー

    @objc func copy(_ sender: Any?) {
        let chosen = selectedItems

        guard !chosen.isEmpty else {
            NSSound.beep()
            return
        }

        let plainText = chosen
            .map { $0.character }
            .joined()

        let copyFont = iconFont
            ?? NSFont.systemFont(ofSize: 36)

        let attributedText = NSAttributedString(
            string: plainText,
            attributes: [
                .font: copyFont,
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
                    .documentType:
                        NSAttributedString.DocumentType.rtf
                ]
            )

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
                "RTF生成に失敗しました: " +
                error.localizedDescription
            )

            NSSound.beep()
        }
    }

    // MARK: メニューの有効・無効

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
