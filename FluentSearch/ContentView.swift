import SwiftUI
import Combine
import AppKit

enum FluentStyle: String, CaseIterable, Identifiable {
    case filled = "FluentSystemIcons-Filled"
    case light = "FluentSystemIcons-Light"
    case regular = "FluentSystemIcons-Regular"
    case resizable = "FluentSystemIcons-Resizable"

    var id: String { rawValue }
    var fontName: String { rawValue }
    var jsonFileName: String { "\(rawValue).json" }
}

@MainActor
final class FluentIconLookupViewModel: ObservableObject {
    @Published var queryText: String = "" {
        didSet {
            updateSearchAvailability()
        }
    }

    @Published var isSearchEnabled: Bool = false
    @Published var outputs: [FluentStyle: String] = [
        .filled: "",
        .light: "",
        .regular: "",
        .resizable: ""
    ]
    @Published var statusMessage: String = "3文字以上のアイコン名（例: ic_fluent_access_time_20_filled または save）を入力してください。"

    private var mapsByStyle: [FluentStyle: [String: UInt32]] = [:]
    private var allKeys: [String] = []
    private var loadedFonts: [FluentStyle: NSFont] = [:]

    private let excludedTerms: Set<String> = [
        "ic",
        "fluent",
        "ic_",
        "ic_fluent",
        "_"
    ]

    init() {
        loadFonts()
        loadJSONDictionaries()
        updateSearchAvailability()
    }

    func executeSearch() {
        updateSearchAvailability()
        guard isSearchEnabled else { return }

        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        let exactMatches = allKeys.filter { $0 == trimmed }
        let matchedKeys: [String]

        if !exactMatches.isEmpty {
            matchedKeys = exactMatches
        } else {
            let lowered = trimmed.lowercased()
            matchedKeys = allKeys.filter { $0.lowercased().contains(lowered) }
        }

        guard !matchedKeys.isEmpty else {
            for style in FluentStyle.allCases {
                outputs[style] = "〓"
            }
            statusMessage = "一致するキーが見つかりませんでした（〓）。"
            return
        }

        for style in FluentStyle.allCases {
            if loadedFonts[style] == nil {
                outputs[style] = "?"
                continue
            }

            let dict = mapsByStyle[style] ?? [:]
            var combined = ""

            for key in matchedKeys {
                if let codePoint = dict[key], let scalar = UnicodeScalar(codePoint) {
                    combined.unicodeScalars.append(scalar)
                }
            }

            outputs[style] = combined.isEmpty ? "〓" : combined
        }

        if !exactMatches.isEmpty {
            statusMessage = "完全一致: \(trimmed)"
        } else {
            statusMessage = "部分マッチ: \(matchedKeys.count) 件（\(trimmed)）"
        }
    }

    private func loadFonts() {
        for style in FluentStyle.allCases {
            if let font = NSFont(name: style.fontName, size: 28) {
                loadedFonts[style] = font
            }
        }
    }

    private func loadJSONDictionaries() {
        var keySet = Set<String>()

        for style in FluentStyle.allCases {
            let jsonURL = resolveJSONURL(fileName: style.jsonFileName)
            guard let url = jsonURL,
                  let data = try? Data(contentsOf: url),
                  let rawObject = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
                mapsByStyle[style] = [:]
                continue
            }

            var parsed: [String: UInt32] = [:]
            for (key, value) in rawObject {
                if let intVal = value as? Int, intVal >= 0 {
                    parsed[key] = UInt32(intVal)
                    keySet.insert(key)
                } else if let uintVal = value as? UInt32 {
                    parsed[key] = uintVal
                    keySet.insert(key)
                } else if let numVal = value as? NSNumber, numVal.intValue >= 0 {
                    parsed[key] = numVal.uint32Value
                    keySet.insert(key)
                }
            }

            mapsByStyle[style] = parsed
        }

        allKeys = keySet.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func resolveJSONURL(fileName: String) -> URL? {
        if let subURL = Bundle.main.url(forResource: URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent,
                                        withExtension: "json",
                                        subdirectory: "json") {
            return subURL
        }
        let stem = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        return Bundle.main.url(forResource: stem, withExtension: "json")
    }

    private func searchTarget(_ s: String) -> String {
        let lower = s.lowercased()
        let prefix = "ic_fluent_"
        return lower.hasPrefix(prefix) ? String(lower.dropFirst(prefix.count)) : lower
    }

    private func findKeys(_ input: String) -> [String] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if allKeys.contains(trimmed) { return [trimmed] }

        let query = searchTarget(trimmed)
        guard query.filter({ $0 != "_" }).count >= 3 else { return [] }
        return allKeys.filter { searchTarget($0).contains(query) }
    }

    private func updateSearchAvailability() {
        isSearchEnabled = !findKeys(queryText).isEmpty
    }
}

private struct SelectableOutputTextView: NSViewRepresentable {
    let text: String
    let fontName: String
    let fontSize: CGFloat

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .bezelBorder

        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = true
        textView.backgroundColor = NSColor.textBackgroundColor
        textView.textColor = NSColor.labelColor
        textView.textContainerInset = NSSize(width: 10, height: 8)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let textView = nsView.documentView as? NSTextView else { return }

        let targetFont: NSFont
        if text == "?" {
            targetFont = NSFont.monospacedSystemFont(ofSize: 18, weight: .medium)
        } else {
            targetFont = NSFont(name: fontName, size: fontSize) ?? NSFont.systemFont(ofSize: 18)
        }

        if textView.string != text || textView.font != targetFont {
            textView.string = text
            textView.font = targetFont
            textView.textColor = NSColor.labelColor
        }
    }
}

struct ContentView: View {
    @StateObject private var viewModel = FluentIconLookupViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                TextField("アイコン名を入力（例: ic_fluent_access_time_20_filled または save）", text: $viewModel.queryText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 14))
                    .onSubmit {
                        if viewModel.isSearchEnabled {
                            viewModel.executeSearch()
                        }
                    }

                Button("検索") {
                    viewModel.executeSearch()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!viewModel.isSearchEnabled)
            }

            Text(viewModel.statusMessage)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Divider()

            VStack(spacing: 12) {
                ForEach(FluentStyle.allCases) { style in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(style.rawValue) の戻り値")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)

                        SelectableOutputTextView(
                            text: viewModel.outputs[style] ?? "",
                            fontName: style.fontName,
                            fontSize: 32
                        )
                        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(18)
                .frame(width: 720, height: 480)
                .onDisappear {
                    NSApplication.shared.terminate(nil)
                
        }
    }
}

#Preview {
    ContentView()

}
