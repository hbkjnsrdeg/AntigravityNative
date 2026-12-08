import SwiftUI
import UIKit

struct ChannelBadge: View {
    let channel: Channel
    let latencyMs: Int?

    private var tint: Color {
        switch channel {
        case .lan: return Color.green
        case .relay: return Color.blue
        case .offline: return Color.red
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
            Text(channel.badgeText)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(tint)
            if channel == .lan, let latency = latencyMs {
                Text(String(latency) + "ms")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(Color(UIColor.secondaryLabel))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tint.opacity(0.14))
        .clipShape(Capsule())
    }
}

struct InfoRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .foregroundColor(Color(UIColor.secondaryLabel))
            Spacer(minLength: 12)
            Text(value)
                .multilineTextAlignment(.trailing)
                .foregroundColor(Color(UIColor.label))
        }
        .font(.footnote)
    }
}

struct MonospaceBox: View {
    let text: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(text.isEmpty ? "(空)" : text)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Color(UIColor.label))
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(UIColor.secondarySystemBackground))
        .cornerRadius(8)
    }
}

struct MarkdownTextView: View {
    let text: String

    private var attributed: AttributedString? {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return try? AttributedString(markdown: text, options: options)
    }

    var body: some View {
        Group {
            if let attributed = attributed {
                Text(attributed)
                    .font(.system(size: 15))
                    .foregroundColor(Color(UIColor.label))
            } else {
                Text(text)
                    .font(.system(size: 15))
                    .foregroundColor(Color(UIColor.label))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct StatusBadge: View {
    let status: SessionStatus

    private var tint: Color {
        switch status {
        case .idle: return Color(UIColor.secondaryLabel)
        case .running: return Color.green
        case .waitingApproval: return Color.orange
        case .errored: return Color.red
        case .unknown: return Color(UIColor.tertiaryLabel)
        }
    }

    var body: some View {
        Text(status.title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.14))
            .clipShape(Capsule())
    }
}
