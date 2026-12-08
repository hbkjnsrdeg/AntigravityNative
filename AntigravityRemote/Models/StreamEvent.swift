import Foundation

enum StreamEventType: String, Decodable, Equatable {
    case textDelta = "text_delta"
    case thinkingDelta = "thinking_delta"
    case toolStart = "tool_start"
    case toolOutput = "tool_output"
    case toolEnd = "tool_end"
    case approvalRequired = "approval_required"
    case statusChanged = "status_changed"
    case done
    case error
    case unknown

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = StreamEventType(rawValue: raw) ?? .unknown
    }
}

struct StreamEvent: Decodable {
    var type: StreamEventType
    var sessionId: String?
    var blockId: String?
    var text: String?
    var toolName: String?
    var toolInput: String?
    var toolOutput: String?
    var status: String?
    var approvalId: String?
    var command: String?
    var diff: String?
    var message: String?

    private enum CodingKeys: String, CodingKey {
        case type
        case event
        case sessionId
        case blockId
        case id
        case text
        case delta
        case toolName
        case name
        case toolInput
        case toolOutput
        case output
        case status
        case approvalId
        case command
        case diff
        case message
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let typed = try? container.decode(StreamEventType.self, forKey: .type) {
            type = typed
        } else if let typed = try? container.decode(StreamEventType.self, forKey: .event) {
            type = typed
        } else {
            type = .unknown
        }
        sessionId = container.lenientString(.sessionId)
        blockId = container.lenientString(.blockId) ?? container.lenientString(.id)
        text = container.lenientString(.text) ?? container.lenientString(.delta)
        toolName = container.lenientString(.toolName) ?? container.lenientString(.name)
        toolInput = container.lenientString(.toolInput)
        toolOutput = container.lenientString(.toolOutput) ?? container.lenientString(.output)
        status = container.lenientString(.status)
        approvalId = container.lenientString(.approvalId)
        command = container.lenientString(.command)
        diff = container.lenientString(.diff)
        message = container.lenientString(.message)
    }

    static func decode(from data: Data) -> StreamEvent? {
        return try? JSONCoding.makeDecoder().decode(StreamEvent.self, from: data)
    }
}
