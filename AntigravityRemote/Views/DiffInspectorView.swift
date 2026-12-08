import SwiftUI
import UIKit

struct DiffLine: Identifiable {
    let id: Int
    let text: String

    var tint: Color {
        if text.hasPrefix("@@") { return Color.blue }
        if text.hasPrefix("+") && !text.hasPrefix("+++") { return Color.green }
        if text.hasPrefix("-") && !text.hasPrefix("---") { return Color.red }
        return Color(UIColor.label)
    }

    var background: Color {
        if text.hasPrefix("@@") { return Color.blue.opacity(0.08) }
        if text.hasPrefix("+") && !text.hasPrefix("+++") { return Color.green.opacity(0.10) }
        if text.hasPrefix("-") && !text.hasPrefix("---") { return Color.red.opacity(0.10) }
        return Color.clear
    }
}

struct DiffInspectorView: View {
    @Environment(\.presentationMode) private var presentationMode

    let files: [DiffFile]

    var body: some View {
        NavigationView {
            List {
                if files.isEmpty {
                    Section {
                        Text("当前会话暂无代码变更")
                            .font(.footnote)
                            .foregroundColor(Color(UIColor.secondaryLabel))
                    }
                }

                ForEach(files) { file in
                    Section(header: fileHeader(file)) {
                        ForEach(lines(for: file)) { line in
                            Text(line.text)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(line.tint)
                                .padding(.vertical, 1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(line.background)
                        }
                    }
                }
            }
            .listStyle(GroupedListStyle())
            .navigationTitle("代码变更")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func fileHeader(_ file: DiffFile) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(file.path)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(Color(UIColor.label))
                .lineLimit(2)
            HStack(spacing: 8) {
                Text("+" + String(file.additions))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.green)
                Text("-" + String(file.deletions))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.red)
            }
        }
        .padding(.vertical, 2)
    }

    private func lines(for file: DiffFile) -> [DiffLine] {
        var result: [DiffLine] = []
        let rawLines = file.patch.components(separatedBy: "\n")
        for (index, line) in rawLines.enumerated() {
            result.append(DiffLine(id: index, text: line.isEmpty ? " " : line))
        }
        return result
    }
}
