import Foundation

enum SessionStatus: String, Codable, Equatable {
    case idle
    case running
    case waitingApproval = "waiting_approval"
    case errored
    case unknown

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = SessionStatus(rawValue: raw) ?? .unknown
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    var title: String {
        switch self {
        case .idle: return "空闲"
        case .running: return "运行中"
        case .waitingApproval: return "等待审批"
        case .errored: return "出错"
        case .unknown: return "未知"
        }
    }

    var isBusy: Bool {
        return self == .running || self == .waitingApproval
    }
}

struct SessionSummary: Identifiable, Equatable {
    var id: String
    var title: String
    var status: SessionStatus
    var workspace: String?
    var model: String?
    var preview: String?
    var updatedAt: String?

    var updatedAtDisplay: String {
        return DateDisplay.relative(updatedAt)
    }

    var subtitle: String {
        var parts: [String] = []
        if let model = model, !model.isEmpty { parts.append(model) }
        if let workspace = workspace, !workspace.isEmpty { parts.append(workspace) }
        if let preview = preview, !preview.isEmpty { parts.append(preview) }
        if parts.isEmpty { return status.title }
        return parts.joined(separator: " · ")
    }
}

extension SessionSummary: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case name
        case status
        case workspace
        case model
        case preview
        case updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let identifier = container.lenientString(.id) ?? UUID().uuidString
        id = identifier
        let rawTitle = container.lenientString(.title) ?? container.lenientString(.name)
        title = (rawTitle?.isEmpty == false) ? (rawTitle ?? "未命名会话") : "未命名会话"
        let rawStatus = container.lenientString(.status) ?? "idle"
        status = SessionStatus(rawValue: rawStatus) ?? .unknown
        workspace = container.lenientString(.workspace)
        model = container.lenientString(.model)
        preview = container.lenientString(.preview)
        updatedAt = container.lenientString(.updatedAt)
    }
}

enum BlockType: String, Decodable, Equatable {
    case text
    case thinking
    case toolCall = "tool_call"
    case approval
    case error
    case unknown

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        switch raw {
        case "text", "content", "markdown", "message": self = .text
        case "thinking", "reasoning", "thought": self = .thinking
        case "tool_call", "tool", "tool_use", "tool_result": self = .toolCall
        case "approval", "approval_required", "approval_request": self = .approval
        case "error", "failure": self = .error
        default: self = .unknown
        }
    }
}

enum ToolStatus: String, Decodable, Equatable {
    case pending
    case running
    case succeeded
    case failed
    case unknown

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        switch raw {
        case "pending", "queued": self = .pending
        case "running", "started", "in_progress": self = .running
        case "succeeded", "success", "done", "completed", "ok": self = .succeeded
        case "failed", "error", "rejected": self = .failed
        default: self = .unknown
        }
    }

    var symbolName: String {
        switch self {
        case .pending: return "clock"
        case .running: return "arrow.triangle.2.circlepath"
        case .succeeded: return "checkmark.circle.fill"
        case .failed: return "xmark.octagon.fill"
        case .unknown: return "questionmark.circle"
        }
    }
}

struct MessageBlock: Identifiable, Equatable {
    var id: String
    var type: BlockType
    var text: String?
    var toolName: String?
    var toolInput: String?
    var toolOutput: String?
    var toolStatus: ToolStatus?
    var approvalId: String?
    var command: String?
    var diff: String?
    var resolved: Bool?

    init(id: String = UUID().uuidString,
         type: BlockType,
         text: String? = nil,
         toolName: String? = nil,
         toolInput: String? = nil,
         toolOutput: String? = nil,
         toolStatus: ToolStatus? = nil,
         approvalId: String? = nil,
         command: String? = nil,
         diff: String? = nil,
         resolved: Bool? = nil) {
        self.id = id
        self.type = type
        self.text = text
        self.toolName = toolName
        self.toolInput = toolInput
        self.toolOutput = toolOutput
        self.toolStatus = toolStatus
        self.approvalId = approvalId
        self.command = command
        self.diff = diff
        self.resolved = resolved
    }

    var isPendingApproval: Bool {
        return type == .approval && (resolved != true)
    }
}

extension MessageBlock: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id
        case type
        case text
        case content
        case toolName
        case name
        case toolInput
        case input
        case arguments
        case toolOutput
        case output
        case result
        case toolStatus
        case status
        case approvalId
        case command
        case diff
        case patch
        case resolved
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = container.lenientString(.id) ?? UUID().uuidString
        type = (try? container.decode(BlockType.self, forKey: .type)) ?? .text
        let textValue = container.lenientString(.text) ?? container.lenientString(.content)
        text = textValue
        toolName = container.lenientString(.toolName) ?? container.lenientString(.name)
        toolInput = container.lenientString(.toolInput)
            ?? container.lenientString(.input)
            ?? container.lenientString(.arguments)
        toolOutput = container.lenientString(.toolOutput)
            ?? container.lenientString(.output)
            ?? container.lenientString(.result)
        let rawStatus = container.lenientString(.toolStatus) ?? container.lenientString(.status)
        if let rawStatus = rawStatus {
            toolStatus = ToolStatus(rawValue: rawStatus) ?? .unknown
        } else {
            toolStatus = nil
        }
        approvalId = container.lenientString(.approvalId)
        command = container.lenientString(.command)
        diff = container.lenientString(.diff) ?? container.lenientString(.patch)
        resolved = container.lenientBool(.resolved)
    }
}

struct ChatMessage: Identifiable, Equatable {
    var id: String
    var role: String
    var createdAt: String?
    var blocks: [MessageBlock]

    init(id: String = UUID().uuidString,
         role: String,
         createdAt: String? = nil,
         blocks: [MessageBlock] = []) {
        self.id = id
        self.role = role
        self.createdAt = createdAt
        self.blocks = blocks
    }

    var isUser: Bool {
        return role == "user" || role == "human"
    }

    var isAssistant: Bool {
        return role == "assistant" || role == "agent" || role == "model"
    }
}

extension ChatMessage: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id
        case role
        case createdAt
        case blocks
        case parts
        case content
        case text
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = container.lenientString(.id) ?? UUID().uuidString
        role = container.lenientString(.role) ?? "assistant"
        createdAt = container.lenientString(.createdAt)

        if let blocks = try? container.decode([MessageBlock].self, forKey: .blocks) {
            self.blocks = blocks
        } else if let parts = try? container.decode([MessageBlock].self, forKey: .parts) {
            self.blocks = parts
        } else if let text = container.lenientString(.text) ?? container.lenientString(.content) {
            self.blocks = [MessageBlock(type: .text, text: text)]
        } else {
            self.blocks = []
        }
    }
}

enum DateDisplay {
    static func relative(_ raw: String?) -> String {
        guard let raw = raw, !raw.isEmpty else { return "" }
        if let date = parse(raw) {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .short
            return formatter.localizedString(for: date, relativeTo: Date())
        }
        return raw
    }

    static func parse(_ raw: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: raw) { return date }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: raw) { return date }
        if let seconds = Double(raw) {
            return Date(timeIntervalSince1970: seconds > 1_000_000_000_000 ? seconds / 1000.0 : seconds)
        }
        return nil
    }
}
