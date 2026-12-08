import Foundation

final class ChatViewModel: ObservableObject {
    @Published private(set) var messages: [ChatMessage] = []
    @Published var draft: String = ""
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var isSending: Bool = false
    @Published private(set) var isStreaming: Bool = false
    @Published private(set) var statusText: String = ""
    @Published var errorText: String?
    @Published private(set) var diffFiles: [DiffFile] = []
    @Published private(set) var isLoadingDiff: Bool = false

    let sessionId: String
    private var stream: SessionStreamClient?

    init(sessionId: String) {
        self.sessionId = sessionId
    }

    deinit {
        stream?.disconnect()
        stream = nil
    }

    // MARK: - 拉取

    func load(connection: ConnectionManager) async {
        guard let client = connection.makeClient() else {
            await MainActor.run { self.errorText = "未配置节点" }
            return
        }
        await MainActor.run { self.isLoading = true }
        do {
            let list = try await client.messages(sessionId: sessionId)
            await MainActor.run {
                self.messages = list
                self.isLoading = false
                self.errorText = nil
            }
        } catch {
            await MainActor.run {
                self.errorText = error.localizedDescription
                self.isLoading = false
                connection.handleRequestFailure()
            }
        }
    }

    // MARK: - 发送 / 停止 / 审批

    func send(connection: ConnectionManager) async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard let client = connection.makeClient() else {
            await MainActor.run { self.errorText = "未配置节点" }
            return
        }

        await MainActor.run {
            self.draft = ""
            self.isSending = true
            self.statusText = "发送中"
            self.messages.append(ChatMessage(role: "user", blocks: [MessageBlock(type: .text, text: text)]))
        }

        do {
            try await client.sendMessage(sessionId: sessionId, text: text)
            await MainActor.run {
                self.isSending = false
                self.statusText = "已发送，等待响应"
            }
            startStream(connection: connection)
        } catch {
            await MainActor.run {
                self.errorText = error.localizedDescription
                self.isSending = false
                self.statusText = "发送失败"
                connection.handleRequestFailure()
            }
        }
    }

    func cancelRun(connection: ConnectionManager) async {
        guard let client = connection.makeClient() else { return }
        do {
            try await client.cancel(sessionId: sessionId)
            await MainActor.run { self.statusText = "已请求中断" }
        } catch {
            await MainActor.run {
                self.errorText = error.localizedDescription
                connection.handleRequestFailure()
            }
        }
    }

    func approve(connection: ConnectionManager, approvalId: String, approved: Bool) async {
        guard let client = connection.makeClient() else { return }
        do {
            try await client.submitApproval(sessionId: sessionId,
                                            approvalId: approvalId,
                                            approved: approved,
                                            comment: nil)
            await MainActor.run {
                self.markApprovalResolved(approvalId: approvalId, resolved: true)
                self.statusText = approved ? "已批准执行" : "已拒绝执行"
            }
        } catch {
            await MainActor.run {
                self.errorText = error.localizedDescription
                connection.handleRequestFailure()
            }
        }
    }

    func loadDiff(connection: ConnectionManager) async {
        guard let client = connection.makeClient() else { return }
        await MainActor.run { self.isLoadingDiff = true }
        do {
            let files = try await client.diff(sessionId: sessionId)
            await MainActor.run {
                self.diffFiles = files
                self.isLoadingDiff = false
            }
        } catch {
            await MainActor.run {
                self.errorText = error.localizedDescription
                self.isLoadingDiff = false
                connection.handleRequestFailure()
            }
        }
    }

    // MARK: - 实时流

    func startStream(connection: ConnectionManager) {
        guard let url = connection.webSocketURL(sessionId: sessionId) else { return }
        stream?.disconnect()

        let client = SessionStreamClient()
        stream = client
        isStreaming = true

        let token = connection.activeProfile.flatMap { connection.token(for: $0) }
        let allowSelfSigned = connection.activeProfile?.trustSelfSigned ?? false

        client.connect(url: url,
                       token: token,
                       allowSelfSigned: allowSelfSigned,
                       onEvent: { [weak self] event in
                           DispatchQueue.main.async {
                               self?.apply(event: event)
                           }
                       },
                       onClosed: { [weak self] message in
                           DispatchQueue.main.async {
                               self?.isStreaming = false
                               if let message = message, !message.isEmpty {
                                   self?.statusText = "流已断开：" + message
                               }
                               connection.handleStreamDisconnect()
                           }
                       })
    }

    func stopStream() {
        stream?.disconnect()
        stream = nil
        isStreaming = false
    }

    // MARK: - 事件应用

    private func apply(event: StreamEvent) {
        switch event.type {
        case .textDelta:
            appendDelta(text: event.text, blockId: event.blockId, type: .text)
            statusText = "接收中"
        case .thinkingDelta:
            appendDelta(text: event.text, blockId: event.blockId, type: .thinking)
            statusText = "思考中"
        case .toolStart:
            appendToolStart(event: event)
            statusText = "调用工具"
        case .toolOutput:
            appendToolOutput(event: event)
        case .toolEnd:
            finishTool(event: event)
        case .approvalRequired:
            appendApproval(event: event)
            statusText = "等待审批"
        case .statusChanged:
            if let status = event.status, !status.isEmpty {
                statusText = status
            }
        case .done:
            isStreaming = false
            statusText = "已完成"
        case .error:
            errorText = event.message ?? "远端返回错误"
            isStreaming = false
            statusText = "出错"
        case .unknown:
            break
        }
    }

    private func assistantIndex(createIfMissing: Bool) -> Int? {
        if let index = messages.lastIndex(where: { $0.isAssistant }) {
            return index
        }
        if createIfMissing {
            messages.append(ChatMessage(role: "assistant", blocks: []))
            return messages.count - 1
        }
        return nil
    }

    private func appendDelta(text: String?, blockId: String?, type: BlockType) {
        guard let text = text, !text.isEmpty else { return }
        guard let messageIndex = assistantIndex(createIfMissing: true) else { return }
        var blocks = messages[messageIndex].blocks

        var targetIndex: Int?
        if let blockId = blockId {
            targetIndex = blocks.firstIndex(where: { $0.id == blockId })
        }
        if targetIndex == nil {
            targetIndex = blocks.lastIndex(where: { $0.type == type })
        }
        if let index = targetIndex {
            var block = blocks[index]
            block.text = (block.text ?? "") + text
            blocks[index] = block
        } else {
            let identifier = blockId ?? UUID().uuidString
            blocks.append(MessageBlock(id: identifier, type: type, text: text))
        }
        messages[messageIndex].blocks = blocks
    }

    private func appendToolStart(event: StreamEvent) {
        guard let messageIndex = assistantIndex(createIfMissing: true) else { return }
        let identifier = event.blockId ?? UUID().uuidString
        let block = MessageBlock(id: identifier,
                                 type: .toolCall,
                                 toolName: event.toolName ?? "tool",
                                 toolInput: event.toolInput,
                                 toolStatus: .running)
        messages[messageIndex].blocks.append(block)
    }

    private func appendToolOutput(event: StreamEvent) {
        guard let messageIndex = assistantIndex(createIfMissing: false) else { return }
        var blocks = messages[messageIndex].blocks
        let identifier = event.blockId
        var target: Int?
        if let identifier = identifier {
            target = blocks.firstIndex(where: { $0.id == identifier })
        }
        if target == nil {
            target = blocks.lastIndex(where: { $0.type == .toolCall })
        }
        guard let index = target else { return }
        var block = blocks[index]
        block.toolOutput = (block.toolOutput ?? "") + (event.toolOutput ?? event.text ?? "")
        blocks[index] = block
        messages[messageIndex].blocks = blocks
    }

    private func finishTool(event: StreamEvent) {
        guard let messageIndex = assistantIndex(createIfMissing: false) else { return }
        var blocks = messages[messageIndex].blocks
        var target: Int?
        if let identifier = event.blockId {
            target = blocks.firstIndex(where: { $0.id == identifier })
        }
        if target == nil {
            target = blocks.lastIndex(where: { $0.type == .toolCall })
        }
        guard let index = target else { return }
        var block = blocks[index]
        let raw = event.status ?? ""
        block.toolStatus = ToolStatus(rawValue: raw) ?? .succeeded
        if let output = event.toolOutput, !output.isEmpty {
            block.toolOutput = output
        }
        blocks[index] = block
        messages[messageIndex].blocks = blocks
    }

    private func appendApproval(event: StreamEvent) {
        guard let messageIndex = assistantIndex(createIfMissing: true) else { return }
        let block = MessageBlock(id: event.blockId ?? UUID().uuidString,
                                 type: .approval,
                                 approvalId: event.approvalId ?? event.blockId,
                                 command: event.command,
                                 diff: event.diff,
                                 resolved: false)
        messages[messageIndex].blocks.append(block)
    }

    private func markApprovalResolved(approvalId: String, resolved: Bool) {
        for messageIndex in messages.indices {
            var blocks = messages[messageIndex].blocks
            for index in blocks.indices {
                if blocks[index].type == .approval,
                   blocks[index].approvalId == approvalId || blocks[index].id == approvalId {
                    blocks[index].resolved = resolved
                }
            }
            messages[messageIndex].blocks = blocks
        }
    }
}
