import SwiftUI
import UIKit

struct MessageRowView: View {
    let message: ChatMessage
    let onApproval: (String, Bool) -> Void

    var body: some View {
        VStack(alignment: message.isUser ? .trailing : .leading, spacing: 6) {
            ForEach(message.blocks) { block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isUser ? .trailing : .leading)
    }

    @ViewBuilder
    private func blockView(_ block: MessageBlock) -> some View {
        switch block.type {
        case .text:
            textBubble(block.text ?? "")
        case .thinking:
            ThinkingDrawerView(text: block.text ?? "")
        case .toolCall:
            ToolCallCardView(block: block)
        case .approval:
            ApprovalCardView(block: block, onDecision: onApproval)
        case .error:
            Text(block.text ?? "发生错误")
                .font(.footnote)
                .foregroundColor(.red)
                .padding(8)
                .background(Color.red.opacity(0.10))
                .cornerRadius(8)
        case .unknown:
            if let text = block.text, !text.isEmpty {
                textBubble(text)
            }
        }
    }

    private func textBubble(_ text: String) -> some View {
        HStack(spacing: 0) {
            if message.isUser { Spacer(minLength: 36) }
            MarkdownTextView(text: text)
                .padding(10)
                .background(message.isUser
                            ? Color.accentColor.opacity(0.18)
                            : Color(UIColor.secondarySystemBackground))
                .cornerRadius(12)
            if !message.isUser { Spacer(minLength: 36) }
        }
    }
}

struct ThinkingDrawerView: View {
    let text: String
    @State private var expanded: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: {
                expanded.toggle()
            }) {
                HStack(spacing: 6) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                    Text("思考过程")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                }
                .foregroundColor(Color(UIColor.secondaryLabel))
            }
            if expanded {
                Text(text)
                    .font(.system(size: 12))
                    .foregroundColor(Color(UIColor.secondaryLabel))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .background(Color(UIColor.tertiarySystemBackground))
        .cornerRadius(10)
    }
}

struct ToolCallCardView: View {
    let block: MessageBlock
    @State private var expanded: Bool = true

    private var statusTint: Color {
        switch block.toolStatus ?? .unknown {
        case .pending: return Color.gray
        case .running: return Color.blue
        case .succeeded: return Color.green
        case .failed: return Color.red
        case .unknown: return Color.gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: {
                expanded.toggle()
            }) {
                HStack(spacing: 6) {
                    Image(systemName: block.toolStatus?.symbolName ?? "wrench.and.screwdriver")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(statusTint)
                    Text(block.toolName ?? "工具调用")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(UIColor.label))
                    Spacer()
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(UIColor.secondaryLabel))
                }
            }

            if expanded {
                if let input = block.toolInput, !input.isEmpty {
                    Text("参数")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(UIColor.tertiaryLabel))
                    MonospaceBox(text: input)
                }
                if let output = block.toolOutput, !output.isEmpty {
                    Text("输出")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(UIColor.tertiaryLabel))
                    MonospaceBox(text: output)
                }
            }
        }
        .padding(10)
        .background(Color(UIColor.secondarySystemBackground))
        .cornerRadius(10)
    }
}

struct ApprovalCardView: View {
    let block: MessageBlock
    let onDecision: (String, Bool) -> Void

    private var isResolved: Bool {
        return block.resolved == true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.orange)
                Text("需要审批")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color(UIColor.label))
                Spacer()
                if isResolved {
                    Text("已处理")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(UIColor.secondaryLabel))
                }
            }

            if let command = block.command, !command.isEmpty {
                Text("待执行命令")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color(UIColor.tertiaryLabel))
                MonospaceBox(text: command)
            }

            if let diff = block.diff, !diff.isEmpty {
                DisclosureGroup("查看变更") {
                    MonospaceBox(text: diff)
                }
                .font(.system(size: 12))
            }

            if !isResolved {
                HStack(spacing: 10) {
                    Button(action: {
                        onDecision(block.approvalId ?? block.id, true)
                    }) {
                        Text("批准执行")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.green)
                            .cornerRadius(8)
                    }
                    Button(action: {
                        onDecision(block.approvalId ?? block.id, false)
                    }) {
                        Text("拒绝")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.red)
                            .cornerRadius(8)
                    }
                    Spacer()
                }
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.10))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.orange.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(12)
    }
}
