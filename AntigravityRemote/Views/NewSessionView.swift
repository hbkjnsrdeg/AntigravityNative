import SwiftUI

struct NewSessionView: View {
    @Environment(\.presentationMode) private var presentationMode

    @State private var title: String = ""
    @State private var workspace: String = ""

    let onCreate: (String, String) -> Void

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("会话"),
                        footer: Text("工作区为远端机器上的绝对路径，例如 /home/me/project。")) {
                    TextField("标题", text: $title)
                    TextField("远程工作区路径", text: $workspace)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
            }
            .navigationTitle("新建会话")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalTitle = trimmed.isEmpty ? "新会话" : trimmed
                        onCreate(finalTitle, workspace.trimmingCharacters(in: .whitespacesAndNewlines))
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}
