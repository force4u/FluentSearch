# FluentSystemIconsPicker

English | [日本語](README.ja.md)

A small macOS utility app to search Microsoft `fluentui-system-icons` glyphs by icon name and copy the corresponding characters for use in PowerPoint, Keynote, or other applications.

- Version: 1.0
- Bundle ID: `com.cocolog-nifty.quicktimer.FluentSystemIconsPicker`
- Builds into `FluentSystemIconsPicker.app`
- License: CC0 1.0 (Public Domain) — *Note: Microsoft Fluent UI System Icons fonts and JSON files are licensed separately under the MIT License.*

---

## ⚠️ This App Was Written by Gemini

**All source code and this README were written by Gemini (Google), except for any custom app icon.**
The human author defined the specifications, tested the app on an actual Mac, and reported issues during development. All code was written by Gemini.

- Model used: Gemini 3 Flash
- Gemini wrote the code in an environment where it could not build or run the app directly. All building and verification were performed manually on the author's Mac.
- Therefore, bugs may exist. Please use this software at your own risk.

---

## What Is This App For?

When using `fluentui-system-icons` (TTF icon fonts) in tools like PowerPoint, you need the actual Unicode character mapped to an icon's object name (such as `ic_fluent_bot_sparkle_48_filled` or `ic_fluent_access_time_20_filled`).

This app preloads the icon name-to-codepoint JSON mappings bundled in `Contents/Resources/json/` and renders matching glyphs across all four font styles so you can easily select and copy (`⌘C`) them.

## Prerequisites

- The `fluentui-system-icons` TrueType fonts must be installed on your Mac (e.g., in `/Library/Fonts/` or `~/Library/Fonts/`):
  - `FluentSystemIcons-Filled`
  - `FluentSystemIcons-Light`
  - `FluentSystemIcons-Regular`
  - `FluentSystemIcons-Resizable`

## Features

| Action / Element | Behavior |
|---|---|
| **Search Input** | Enter an exact icon name (e.g., `ic_fluent_access_time_20_filled`) or a partial keyword (e.g., `save`). |
| **Search Button Validation** | Disabled when the query is 2 characters or fewer, consists only of broad prefixes/separators (`ic`, `fluent`, `ic_`, `ic_fluent`, `_`), or has no matching keys in the JSON dictionaries. |
| **4-Style Glyph Output** | Displays the corresponding character(s) rendered with `FluentSystemIcons-Filled`, `FluentSystemIcons-Light`, `FluentSystemIcons-Regular`, and `FluentSystemIcons-Resizable`. |
| **Copy (`⌘C`)** | Each output field is selectable so you can copy glyphs with `⌘C` and paste them into PowerPoint or other apps. |
| **Fallback Indicators** | Displays `?` if a font is not installed/loaded, and `〓` if no matching glyph is found. |
| **Quit on Window Close** | Closing the main window terminates the application. |

## Bundled JSON Resources

At launch, the app loads the following JSON files from `Contents/Resources/json/`:

- `FluentSystemIcons-Filled.json`
- `FluentSystemIcons-Light.json`
- `FluentSystemIcons-Regular.json`
- `FluentSystemIcons-Resizable.json`

## System Requirements

- macOS 27 or later (Apple Silicon)
- Xcode is required to build from source

## How to Build

1. Open the Xcode project in this repository.
2. Ensure the `json` folder containing the four `FluentSystemIcons-*.json` files is included in the app target's **Copy Bundle Resources**.
3. Keep Signing set to **Sign to Run Locally** (ad-hoc signing) and press `⌘R` to build and run.

No Apple Developer Program membership is required.

## Source Structure

| File | Role |
|---|---|
| `FluentSystemIconsPickerApp.swift` | App entry point |
| `ContentView.swift` | `FluentIconLookupViewModel` (font loading, JSON dictionary parsing, search filtering) and SwiftUI / `NSTextView` output UI |

## Known Notes

- Tested only on the author's Mac (macOS 27). Operation on other environments is not guaranteed.
- To display icons properly after pasting into PowerPoint or other apps, set the text font in the target app to the corresponding `FluentSystemIcons-*` font.

## License & Third-Party Notice

### 1. Application Source Code & Documentation (CC0 1.0)
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/).
For humans utilizing, quoting, modifying, redistributing, or commercially using the original source code and documentation in this repository, you may treat it as being in the Public Domain. Provided as-is, without warranty of any kind.

### 2. Third-Party Assets: Fluent UI System Icons (Separate License)
The **Fluent UI System Icons** font files (`FluentSystemIcons-*.ttf`) and character mapping JSON files (`FluentSystemIcons-*.json`) are created and copyrighted by **Microsoft Corporation** and are **NOT** covered by CC0. They are licensed separately under the MIT License:
- License: https://github.com/microsoft/fluentui-system-icons/blob/main/LICENSE

### 3. AI / Machine Learning Use
We welcome the use of the original source code and documentation in this repository for training AI models and machine learning datasets. If an AI model generates outputs identical or substantially similar to this software, we kindly request that a link to this repository or author credit be displayed to the end-user.
