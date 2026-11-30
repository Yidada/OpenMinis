// Tests for [T-composer-placeholder-wechat] + [T-composer-placeholder-overflow].
//
// The composer's empty state is WeChat's: ONE short fixed line that talks
// about the field itself ("Hold to talk" / 可按住 转文字), no soul name, no
// feature rotation. That is the only shape that fits a one-line composer on
// every width and locale.
//
// The historical name of this file is "wrap" because the placeholder used to
// be allowed to wrap; that put a second line below the one-line-tall text
// view, which lands outside the bar and under the keyboard now that the
// composer is a single row. The label is single-line + shrink-to-fit +
// ellipsis today, so even a long string cannot escape the field.
//
// Run with an iOS SDK (UIKit is required to measure real Auto Layout):
//   SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
//   swiftc -sdk "$SDK" -target arm64-apple-ios17.0-simulator \
//     ComposerPlaceholderWrapTests.swift -o /tmp/t && /tmp/t
//
// Section [4] re-reads the shipping source and [5] the string catalog, so a
// later edit cannot quietly put a sentence back in the field or ship the
// placeholder untranslated.

import UIKit
import Foundation

var failures = 0
func check(_ label: String, _ actual: Bool, _ expected: Bool = true) {
    if actual == expected { print("  ✅ \(label)") }
    else { print("  ❌ \(label) — expected \(expected), got \(actual)"); failures += 1 }
}

let inputFont = UIFont.systemFont(ofSize: 16.5)

/// Mirrors makeUIView's placeholder setup after the fix.
func shippingLabel(text: String, tvWidth: CGFloat) -> UILabel {
    let tv = UITextView(frame: CGRect(x: 0, y: 0, width: tvWidth, height: 44))
    tv.textContainerInset = .zero
    tv.textContainer.lineFragmentPadding = 0

    let label = UILabel()
    label.text = text
    label.font = inputFont
    label.numberOfLines = 1
    label.lineBreakMode = .byTruncatingTail
    label.adjustsFontSizeToFitWidth = true
    label.minimumScaleFactor = 0.75
    label.baselineAdjustment = .alignCenters
    label.translatesAutoresizingMaskIntoConstraints = false
    tv.addSubview(label)
    NSLayoutConstraint.activate([
        label.leadingAnchor.constraint(equalTo: tv.leadingAnchor),
        label.topAnchor.constraint(equalTo: tv.topAnchor),
        label.widthAnchor.constraint(equalTo: tv.widthAnchor),
    ])
    tv.setNeedsLayout(); tv.layoutIfNeeded()
    return label
}

/// The wrapped setup this replaces, kept so the regression stays reproducible.
func wrappedLabel(text: String, tvWidth: CGFloat) -> UILabel {
    let tv = UITextView(frame: CGRect(x: 0, y: 0, width: tvWidth, height: 44))
    tv.textContainerInset = .zero
    tv.textContainer.lineFragmentPadding = 0

    let label = UILabel()
    label.text = text
    label.font = inputFont
    label.numberOfLines = 0
    label.lineBreakMode = .byWordWrapping
    label.translatesAutoresizingMaskIntoConstraints = false
    tv.addSubview(label)
    NSLayoutConstraint.activate([
        label.leadingAnchor.constraint(equalTo: tv.leadingAnchor),
        label.topAnchor.constraint(equalTo: tv.topAnchor),
        label.widthAnchor.constraint(equalTo: tv.widthAnchor),
    ])
    tv.setNeedsLayout(); tv.layoutIfNeeded()
    return label
}

// The shipping hint, plus the longest strings the field could ever be asked
// to show (the retired tip rotation, and a translation that runs long) — the
// point is that nothing escapes the field, whatever the copy.
let shippedHint = "Hold to talk"
let stressStrings = [
    "Long-press anywhere in a reply to select and copy it all",
    "Удерживайте, чтобы говорить",
    "Pindutin nang matagal para magsalita",
    "Message Minis (@ to mention files)",
]

// Phone-class and narrow composer widths. 283pt is the field width in the
// 2026-11-30 screenshot, where the old copy failed to fit at 16.5pt.
let widths: [CGFloat] = [200, 240, 283, 320, 390]
let lineHeight = inputFont.lineHeight

print("\n[1] The placeholder never grows a second line")
for w in widths {
    for text in [shippedHint] + stressStrings {
        let f = shippingLabel(text: text, tvWidth: w).frame
        check("w=\(Int(w)): \"\(text.prefix(24))…\" one line",
              f.height <= lineHeight + 0.5)
        check("w=\(Int(w)): \"\(text.prefix(24))…\" inside the field (w=\(Int(f.width)))",
              f.width <= w + 0.5)
    }
}

print("\n[2] The regression is real — wrapping DID hang a line below the field")
let wrapped = wrappedLabel(text: stressStrings[0], tvWidth: 240)
check("wrapped setup is >1 line tall (h=\(String(format: "%.1f", wrapped.frame.height)))",
      wrapped.frame.height > lineHeight + 0.5)

print("\n[3] The shipping hint fits at full size, no shrinking needed")
let needed = (shippedHint as NSString).size(withAttributes: [.font: inputFont]).width
print("  ℹ️  \"\(shippedHint)\" measures \(Int(needed))pt")
for w in widths {
    check("fits at 16.5pt in \(Int(w))pt", needed <= w)
}

print("\n[4] Shipping source keeps the contract")
func source(_ rel: String) -> String {
    let here = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return (try? String(contentsOf: here.appendingPathComponent(rel), encoding: .utf8)) ?? ""
}
let src = source("Views/Chat/ChatInputBar.swift")
let composer = source("Views/Chat/AIChatView/AIChatView+ComposerControls.swift")
if src.isEmpty || composer.isEmpty {
    // Run under `simctl spawn`, the source tree is outside the simulator's
    // sandbox and #filePath cannot be read. Skip rather than report a failure
    // the code does not have — a false red here would be worse than no check.
    print("  ⏭  source not readable from this sandbox — run the binary directly to include these")
} else {
    check("placeholder is one line", src.contains("placeholderLabel.numberOfLines = 1"))
    check("placeholder truncates rather than wrapping",
          src.contains("placeholderLabel.lineBreakMode = .byTruncatingTail"))
    check("placeholder shrinks to fit", src.contains("placeholderLabel.adjustsFontSizeToFitWidth = true"))
    check("shrink floor is declared", src.contains("placeholderLabel.minimumScaleFactor = 0.75"))
    check("placeholder width is bound to the text view",
          src.contains("placeholderLabel.widthAnchor.constraint(equalTo: tv.widthAnchor)"))
    check("composer shows the WeChat hint",
          composer.contains("placeholder: AppLocalized(\"Hold to talk\")"))
    check("composer does not rotate feature tips",
          composer.contains("placeholderRotation: []"))
}

print("\n[5] The catalog translates the hint everywhere it translates anything")
let catalogPath = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Localizable.xcstrings")
if let data = try? Data(contentsOf: catalogPath),
   let object = try? JSONSerialization.jsonObject(with: data),
   let root = object as? [String: Any],
   let strings = root["strings"] as? [String: Any] {
    // Every locale used anywhere in the catalog — not a hand-maintained list,
    // so adding a language fails here rather than shipping an English hint.
    var allLocales = Set<String>()
    for (_, entry) in strings {
        guard let e = entry as? [String: Any],
              let l = e["localizations"] as? [String: Any] else { continue }
        allLocales.formUnion(l.keys)
    }
    if let hint = strings["Hold to talk"] as? [String: Any],
       let localizations = hint["localizations"] as? [String: Any] {
        let translated = Set(localizations.keys.filter { key in
            guard let unit = (localizations[key] as? [String: Any])?["stringUnit"] as? [String: Any],
                  let value = unit["value"] as? String else { return false }
            return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        })
        let missing = allLocales.subtracting(translated).sorted()
        check("all \(allLocales.count) locales translated (missing: \(missing.isEmpty ? "none" : missing.joined(separator: ", ")))",
              missing.isEmpty)
        check("zh-Hans is WeChat's wording",
              ((localizations["zh-Hans"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
                == "可按住 转文字")
    } else {
        check("catalog has the \"Hold to talk\" entry", false)
    }
} else {
    print("  ⏭  catalog not readable from this sandbox")
}

print("\n\(failures == 0 ? "✅ ALL PASSED" : "❌ \(failures) FAILURE(S)")")
exit(failures == 0 ? 0 : 1)
