import Foundation

/// Compact labeled limits for the menu bar, such as "W42 B18". The parser omits a menu label for
/// lower-priority rows so accounts with several product windows remain readable.
public func menuBarSummary(_ snapshot: UsageSnapshot?) -> String {
    guard let snapshot else { return "—" }
    var used = Set<String>()
    var output: [String] = []

    for window in snapshot.windows {
        guard var label = window.menuLabel, !label.isEmpty else { continue }
        if used.contains(label) {
            let base = label
            var suffix = 2
            while used.contains("\(base)\(suffix)") { suffix += 1 }
            label = "\(base)\(suffix)"
        }
        used.insert(label)
        output.append("\(label)\(Int(window.bar.percent.rounded()))")
        if output.count == 4 { break }
    }

    return output.isEmpty ? "—" : output.joined(separator: " ")
}
