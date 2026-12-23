import SwiftUI

/// Spacing scale; every custom padding and gap uses these.
enum Sp {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, scroll, buttons, apps, pointer, diagnostics

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "通用"
        case .scroll: return "滚动"
        case .buttons: return "按键"
        case .apps: return "应用规则"
        case .pointer: return "指针"
        case .diagnostics: return "诊断"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .scroll: return "arrow.up.and.down"
        case .buttons: return "computermouse.fill"
        case .apps: return "square.grid.2x2.fill"
        case .pointer: return "cursorarrow"
        case .diagnostics: return "waveform.path.ecg"
        }
    }

    var color: Color {
        switch self {
        case .general: return .gray
        case .scroll: return .blue
        case .buttons: return .indigo
        case .apps: return .orange
        case .pointer: return .teal
        case .diagnostics: return .green
        }
    }
}

final class SettingsSelection: ObservableObject {
    @Published var tab: SettingsTab = .general
}

struct SettingsIcon: View {
    let tab: SettingsTab

    var body: some View {
        Image(systemName: tab.symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(RoundedRectangle(cornerRadius: 5).fill(tab.color.gradient))
    }
}

struct StatusValue: View {
    let ok: Bool
    let text: String

    var body: some View {
        HStack(spacing: Sp.xs) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(ok ? .green : .orange)
            Text(text).foregroundStyle(.secondary)
        }
    }
}

struct LevelPicker: View {
    let title: String
    @Binding var level: ThreeLevel

    var body: some View {
        Picker(title, selection: $level) {
            ForEach(ThreeLevel.allCases) { Text($0.label).tag($0) }
        }
        .pickerStyle(.segmented)
    }
}

extension Binding where Value == Bool {
    /// For switches stored as "disabled" flags.
    var inverted: Binding<Bool> {
        Binding(get: { !wrappedValue }, set: { wrappedValue = !$0 })
    }
}

/// Section footer text, leading-aligned like System Settings.
struct Footnote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
