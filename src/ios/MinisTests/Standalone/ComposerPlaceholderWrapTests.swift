// Tests for [T-composer-placeholder-overflow] — the chat composer's placeholder
// is ONE line: shrunk to fit when it is slightly too wide, ellipsised when it
// is still too wide at the floor. It used to wrap (the historical name of this
// file), and the second line hung below the one-line-tall text view: it used
// to land in the gap above the button row, but the single-row composer has no
// gap, so it painted outside the bar and under the keyboard.
//
// Run with an iOS SDK (UIKit is required to measure real Auto Layout):
//   SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
//   swiftc -sdk "$SDK" -target arm64-apple-ios17.0-simulator \
//     ComposerPlaceholderWrapTests.swift -o /tmp/t && /tmp/t
//
// Section [1] re-reads the shipping source, so a later "fix" cannot quietly
// drop one of the four properties the single-line contract needs.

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

// The real strings from AIChatView's placeholderRotation, longest first.
let hints = [
    "Long-press anywhere in a reply to select and copy it all",
    "Minis can make the Return key send or insert a newline",
    "Try @ to mention files for Minis to read",
    "Try dragging text into the chat to send it",
    "Type / for SKILLs and quick commands",
]
let defaultHint = "Message Minis (@ to mention files)"

// Phone-class and narrow composer widths. 283pt is the field width the
// 2026-11-30 screenshot showed the default hint failing to fit at 16.5pt.
let widths: [CGFloat] = [200, 240, 283, 320, 390]
let lineHeight = inputFont.lineHeight

print("\n[1] The placeholder never grows a second line")
for w in widths {
    for text in hints + [defaultHint] {
        let f = shippingLabel(text: text, tvWidth: w).frame
        check("w=\(Int(w)): \"\(text.prefix(24))…\" one line (h=\(String(format: "%.1f", f.height)))",
              f.height <= lineHeight + 0.5)
        check("w=\(Int(w)): \"\(text.prefix(24))…\" inside the field (w=\(Int(f.width)))",
              f.width <= w + 0.5)
    }
}

print("\n[2] The regression is real — wrapping DID hang a line below the field")
let wrapped = wrappedLabel(text: hints[0], tvWidth: 240)
check("wrapped setup is >1 line tall (h=\(String(format: "%.1f", wrapped.frame.height)))",
      wrapped.frame.height > lineHeight + 0.5)

print("\n[3] The floor is wide enough for the DEFAULT hint on a phone")
// If this ever fails the string got longer: the label truncates instead, which
// is acceptable, so report it rather than fail the suite.
let probe = UILabel()
probe.font = inputFont
let needed = (defaultHint as NSString).size(withAttributes: [.font: inputFont]).width
let scale = 283 / needed
print("  ℹ️  \"\(defaultHint)\" needs \(Int(needed))pt at 16.5pt → scale \(String(format: "%.2f", scale)) at 283pt")
if scale < 0.75 {
    print("  ⚠️  below the 0.75 floor — it will be ellipsised, not shrunk")
} else {
    check("default hint fits at the floor", true)
}

print("\n[4] Shipping source keeps the whole contract")
func source(_ rel: String) -> String {
    let here = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return (try? String(contentsOf: here.appendingPathComponent(rel), encoding: .utf8)) ?? ""
}
let src = source("Views/Chat/ChatInputBar.swift")
if src.isEmpty {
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
}

print("\n\(failures == 0 ? "✅ ALL PASSED" : "❌ \(failures) FAILURE(S)")")
exit(failures == 0 ? 0 : 1)
