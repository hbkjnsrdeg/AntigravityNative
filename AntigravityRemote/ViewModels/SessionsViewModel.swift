import Foundation

final class SessionsViewModel: ObservableObject {
    @Published private(set) var sessions: [SessionSummary] = []
    @Published private(set) var isLoading: Bool = false
    @Published var errorText: String?

    func refresh(connection: ConnectionManager) async {
        guard let client = connection.makeClient() else {
            await MainActor.run { self.errorText = "未配置节点，请先在节点页添加" }
            return
        }
        await MainActor.run { self.isLoading = true }
        do {
            let list = try await client.listSessions()
            await MainActor.run {
                self.sessions = list
                self.errorText = nil
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.errorText = error.localizedDescription
                self.isLoading = false
                connection.handleRequestFailure()
            }
        }
    }

    func createSession(connection: ConnectionManager,
                       title: String,
                       workspace: String) async -> SessionSummary? {
        guard let client = connection.makeClient() else {
            await MainActor.run { self.errorText = "未配置节点" }
            return nil
        }
        do {
            let created = try await client.createSession(title: title, workspace: workspace)
            await MainActor.run {
                self.sessions.insert(created, at: 0)
                self.errorText = nil
            }
            return created
        } catch {
            await MainActor.run {
                self.errorText = error.localizedDescription
                connection.handleRequestFailure()
            }
            return nil
        }
    }

    func session(withID id: String) -> SessionSummary? {
        return sessions.first(where: { $0.id == id })
    }
}
