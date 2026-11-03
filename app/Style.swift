// SPDX-License-Identifier: GPL-2.0-or-later
// The look shared by the Print & Scan panel and Two-Sided Scan: colours of the
// dark stage, and the small components on it.

import SwiftUI

enum Palette {
    static let top = Color(red: 0.110, green: 0.114, blue: 0.129)
    static let bottom = Color(red: 0.047, green: 0.051, blue: 0.059)
    static let primary = Color(white: 0.97)
    static let secondary = Color(red: 0.63, green: 0.65, blue: 0.69)
    static let label = Color(red: 0.47, green: 0.49, blue: 0.53)
    static let card = Color.white.opacity(0.045)
    static let cardLine = Color.white.opacity(0.075)
    static let green = Color(red: 0.25, green: 0.86, blue: 0.56)
    static let blue = Color(red: 0.32, green: 0.62, blue: 1.0)
    static let teal = Color(red: 0.20, green: 0.84, blue: 0.78)
    static let amber = Color(red: 1.0, green: 0.73, blue: 0.24)
    static let red = Color(red: 1.0, green: 0.42, blue: 0.42)
    static let gray = Color(red: 0.55, green: 0.57, blue: 0.61)
}

// MARK: - Components

struct StatusDot: View {
    var color: Color
    var glow: Bool

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .shadow(color: color.opacity(glow ? 0.9 : 0.5), radius: glow ? 6 : 3)
    }
}

struct ActivityBar: View {
    var progress: Double?
    var color: Color
    var animate: Bool

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                if let progress {
                    Capsule().fill(color).frame(width: max(4, g.size.width * min(1, progress)))
                        .animation(.easeOut(duration: 0.4), value: progress)
                } else if animate {
                    TimelineView(.animation) { context in
                        sweep(width: g.size.width, t: context.date.timeIntervalSinceReferenceDate)
                    }
                } else {
                    sweep(width: g.size.width, t: 0.6)
                }
            }
        }
        .clipShape(Capsule())
    }

    private func sweep(width: Double, t: Double) -> some View {
        let segment = width * 0.32
        let x = (t.truncatingRemainder(dividingBy: 1.5) / 1.5) * (width + segment) - segment
        return Capsule()
            .fill(LinearGradient(colors: [color.opacity(0), color, color.opacity(0)], startPoint: .leading, endPoint: .trailing))
            .frame(width: segment)
            .offset(x: x)
    }
}

struct FeatureRow<Trailing: View>: View {
    var icon: String
    var title: String
    var detail: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Palette.primary.opacity(0.85))
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.white.opacity(0.06)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.primary)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

struct Check: View {
    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 16))
            .foregroundStyle(Palette.green)
    }
}

struct PillButton: View {
    var title: String
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(hover ? 0.18 : 0.11)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.08)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
