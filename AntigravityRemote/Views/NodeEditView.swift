import SwiftUI
import UIKit

struct NodeEditView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @Environment(\.presentationMode) private var presentationMode

    private let existingID: UUID?

    @State private var name: String
    @State private var lanURL: String
    @State private var relayURL: String
    @State private var apiPrefix: String
    @State private var wsPath: String
    @State private var healthPath: String
    @State private var trustSelfSigned: Bool
    @State private var token: String
    @State private var showValidation: Bool = false
    @State private var validationMessage: String = ""

    init(existing: ServerProfile?) {
        existingID = existing?.id
        _name = State(initialValue: existing?.name ?? "")
        _lanURL = State(initialValue: existing?.lanURL ?? "http://192.168.1.100:8787")
        _relayURL = State(initialValue: existing?.relayURL ?? "https://antigravity.google")
        _apiPrefix = State(initialValue: existing?.apiPrefix ?? "/api")
        _wsPath = State(initialValue: existing?.wsPath ?? "/ws")
        _healthPath = State(initialValue: existing?.healthPath ?? "/api/health")
        _trustSelfSigned = State(initialValue: existing?.trustSelfSigned ?? true)
        _token = State(initialValue: "")
    }

    var body: some View {
        Form {
            Section(header: Text("节点"),
                    footer: Text("局域网地址可省略 http://，例如 192.168.1.20:8787。")) {
                TextField("名称", text: $name)
                TextField("局域网地址", text: $lanURL)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                TextField("中转地址", text: $relayURL)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            }

            Section(header: Text("协议路径")) {
                TextField("REST 前缀", text: $apiPrefix)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                TextField("WebSocket 路径", text: $wsPath)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                TextField("健康检查路径", text: $healthPath)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            }

            Section(header: Text("认证"),
                    footer: Text("Token 使用 iOS 钥匙串按节点加密存储，不会写入 UserDefaults。")) {
                SecureField("Bearer Token / Pairing Secret", text: $token)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            }

            Section(header: Text("安全")) {
                Toggle("允许局域网自签名 HTTPS", isOn: $trustSelfSigned)
            }

            Section(header: Text("预览")) {
                InfoRow(title: "REST", value: restPreview)
                InfoRow(title: "WebSocket", value: wsPreview)
            }

            Section {
                Button(action: save) {
                    Text(existingID == nil ? "新增节点" : "保存修改")
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle(existingID == nil ? "新增节点" : "编辑节点")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadToken)
        .alert(isPresented: $showValidation) {
            Alert(title: Text("无法保存"),
                  message: Text(validationMessage),
                  dismissButton: .default(Text("好")))
        }
    }

    private var restPreview: String {
        let base = ServerProfile.sanitizeBase(lanURL)
        let prefix = ServerProfile.normalizePath(apiPrefix, fallback: "/api")
        return base.isEmpty ? "无效" : base + prefix
    }

    private var wsPreview: String {
        let base = ServerProfile.sanitizeBase(lanURL)
        guard !base.isEmpty, var components = URLComponents(string: base) else { return "无效" }
        components.scheme = (components.scheme == "https") ? "wss" : "ws"
        components.path = ServerProfile.normalizePath(wsPath, fallback: "/ws") + "/sessions/{id}"
        return components.url?.absoluteString ?? "无效"
    }

    private func loadToken() {
        guard let id = existingID else { return }
        if let stored = KeychainStore.read(account: KeychainStore.tokenAccount(for: id)) {
            token = stored
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            validationMessage = "请填写节点名称"
            showValidation = true
            return
        }

        let cleanedLAN = ServerProfile.sanitizeBase(lanURL)
        guard !cleanedLAN.isEmpty, URL(string: cleanedLAN) != nil else {
            validationMessage = "局域网地址无效"
            showValidation = true
            return
        }

        let cleanedRelay = ServerProfile.sanitizeBase(relayURL)
        guard !cleanedRelay.isEmpty, URL(string: cleanedRelay) != nil else {
            validationMessage = "中转地址无效"
            showValidation = true
            return
        }

        let profile = ServerProfile(id: existingID ?? UUID(),
                                    name: trimmedName,
                                    lanURL: cleanedLAN,
                                    relayURL: cleanedRelay,
                                    apiPrefix: ServerProfile.normalizePath(apiPrefix, fallback: "/api"),
                                    wsPath: ServerProfile.normalizePath(wsPath, fallback: "/ws"),
                                    healthPath: ServerProfile.normalizePath(healthPath, fallback: "/api/health"),
                                    trustSelfSigned: trustSelfSigned)

        connection.upsert(profile)
        connection.saveToken(token, for: profile)
        if existingID == nil {
            connection.activate(profile.id)
        }
        presentationMode.wrappedValue.dismiss()
    }
}
