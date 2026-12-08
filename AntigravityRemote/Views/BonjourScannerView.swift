import SwiftUI
import UIKit

struct BonjourScannerView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @EnvironmentObject private var scanner: BonjourScanner

    @State private var query: String = ""
    @State private var onlyAntigravity: Bool = false
    @State private var message: String = ""

    private var filteredServices: [DiscoveredService] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return scanner.services.filter { service in
            if onlyAntigravity && !service.isAntigravity { return false }
            if keyword.isEmpty { return true }
            if service.name.lowercased().contains(keyword) { return true }
            if service.host.lowercased().contains(keyword) { return true }
            if service.type.lowercased().contains(keyword) { return true }
            return false
        }
    }

    var body: some View {
        NavigationView {
            List {
                Section(footer: Text(message.isEmpty
                                     ? "点击服务行中的按钮可把地址写入当前节点，或直接新建节点。"
                                     : message)) {
                    Toggle("仅显示 Antigravity 服务", isOn: $onlyAntigravity)
                    InfoRow(title: "扫描状态", value: scanner.statusText)
                    InfoRow(title: "当前节点", value: connection.activeProfile?.name ?? "无")
                }

                Section(header: Text("发现的服务")) {
                    if filteredServices.isEmpty {
                        Text("暂无匹配服务")
                            .font(.footnote)
                            .foregroundColor(Color(UIColor.secondaryLabel))
                    }
                    ForEach(filteredServices) { service in
                        serviceRow(service)
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .searchable(text: $query,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "搜索服务名 / IP / 类型")
            .navigationTitle("Bonjour")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        if scanner.isScanning {
                            scanner.stop()
                        } else {
                            message = ""
                            scanner.start()
                        }
                    }) {
                        Text(scanner.isScanning ? "停止" : "扫描")
                    }
                }
            }
            .onAppear {
                if scanner.services.isEmpty {
                    scanner.start()
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func serviceRow(_ service: DiscoveredService) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: service.isAntigravity ? "sparkles" : "network")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(service.isAntigravity ? Color.accentColor : Color(UIColor.secondaryLabel))
                Text(service.name)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                Text(String(service.port))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Color(UIColor.secondaryLabel))
            }

            Text(service.host + ":" + String(service.port))
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Color(UIColor.secondaryLabel))

            Text(service.type)
                .font(.system(size: 10))
                .foregroundColor(Color(UIColor.tertiaryLabel))

            Text(service.txtSummary)
                .font(.system(size: 10))
                .foregroundColor(Color(UIColor.tertiaryLabel))
                .lineLimit(2)

            HStack(spacing: 12) {
                Button(action: {
                    connection.updateActiveLAN(url: service.urlString)
                    message = "已将当前节点 LAN 设为 " + service.urlString
                }) {
                    Text("设为 LAN")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(BorderlessButtonStyle())

                Button(action: {
                    let profile = ServerProfile(name: service.name,
                                                lanURL: service.urlString,
                                                relayURL: "https://antigravity.google",
                                                apiPrefix: "/api",
                                                wsPath: "/ws",
                                                healthPath: "/api/health",
                                                trustSelfSigned: true)
                    connection.upsert(profile)
                    message = "已新增节点 " + profile.name
                }) {
                    Text("新建节点")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(BorderlessButtonStyle())
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 4)
    }
}
