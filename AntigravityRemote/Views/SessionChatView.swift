import SwiftUI
import UIKit

struct SessionChatView: View {
    @EnvironmentObject private var connection: ConnectionManager

    let session: SessionSummary

    @StateObject private var viewModel: ChatViewModel
    @State private var showDiff: Bool = false

    init(session: SessionSummary) {
        self.session = session
        _viewModel = StateObject(wrappedValue: ChatViewModel(sessionId: session.id))
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: {
            return viewModel.errorText != nil
        }, set: { newValue in
            if !newValue { viewModel.errorText = nil }
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            StatusBarView()

            if !viewModel.statusText.isEmpty {
                HStack {
                    Text(viewModel.statusText)
                        .font(.system(size: 10))
                        .foregroundColor(Color(UIColor.secondaryLabel))
                    Spacer()
                    if viewModel.isStreaming {
                        Text("实时")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.green)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(viewModel.messages) { message in
                            MessageRowView(message: message) { approvalId, approved in
                                Task {
                                    await viewModel.approve(connection: connection,
                                                            approvalId: approvalId,
                                                            approved: approved)
                                }
                            }
                        }
                        Color.clear
                            .frame(height: 1)
                            .id("bottom")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
                .onChange(of: viewModel.messages.count) { _ in
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                }
            }

            inputBar
        }
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 16) {
                    Button(action: openDiff) {
                        Image(systemName: "doc.text.magnifyingglass")
                    }
                    if viewModel.isStreaming || viewModel.isSending {
                        Button(action: stopRun) {
                            Image(systemName: "stop.circle")
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showDiff) {
            DiffInspectorView(files: viewModel.diffFiles)
        }
        .onAppear(perform: start)
        .onDisappear(perform: stopStream)
        .alert(isPresented: errorBinding) {
            Alert(title: Text("提示"),
                  message: Text(viewModel.errorText ?? ""),
                  dismissButton: .default(Text("好")))
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("输入指令…", text: $viewModel.draft, onCommit: sendDraft)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .autocapitalization(.none)
                .disableAutocorrection(true)
            Button(action: sendDraft) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 16, weight: .semibold))
            }
            .disabled(viewModel.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(UIColor.secondarySystemBackground))
    }

    private func start() {
        Task {
            await viewModel.load(connection: connection)
            viewModel.startStream(connection: connection)
        }
    }

    private func stopStream() {
        viewModel.stopStream()
    }

    private func sendDraft() {
        Task {
            await viewModel.send(connection: connection)
        }
    }

    private func stopRun() {
        Task {
            await viewModel.cancelRun(connection: connection)
        }
    }

    private func openDiff() {
        Task {
            await viewModel.loadDiff(connection: connection)
            await MainActor.run { showDiff = true }
        }
    }
}
