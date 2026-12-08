import SwiftUI
import UIKit

struct NodeListView: View {
    @EnvironmentObject private var connection: ConnectionManager

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("通道"), footer: Text(connection.mode.detail)) {
                    Picker("工作模式", selection: Binding(get: {
                        return connection.mode
                    }, set: { newValue in
                        connection.mode = newValue
                    })) {
                        ForEach(ConnectionMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }

                    Picker("定时探测", selection: Binding(get: {
                        return connection.probeInterval
                    }, set: { newValue in
                        connection.probeInterval = newValue
                    })) {
                        ForEach(ConnectionManager.intervalOptions, id: \.self) { interval in
                            Text(String(Int(interval)) + " 秒").tag(interval)
                        }
                    }
                }

                Section(header: Text("当前状态")) {
                    HStack {
                        Text("通道")
                        Spacer()
                        ChannelBadge(channel: connection.channel, latencyMs: connection.latencyMs)
                    }
                    InfoRow(title: "网络", value: connection.networkText)
                    InfoRow(title: "REST", value: connection.restBaseDisplay)
                    InfoRow(title: "说明", value: connection.statusDetail)
                    InfoRow(title: "探测", value: connection.isProbing ? "进行中" : "空闲")
                    Button(action: {
                        connection.probeNow()
                    }) {
                        Label("立即探测", systemImage: "arrow.triangle.2.circlepath")
                    }
                }

                Section(header: Text("节点"),
                        footer: Text("点按节点可编辑；左滑可删除。Token 保存在系统钥匙串中。")) {
                    ForEach(connection.profiles) { profile in
                        NavigationLink(destination: NodeEditView(existing: profile)) {
                            nodeRow(profile)
                        }
                    }
                    .onDelete(perform: deleteProfiles)

                    NavigationLink(destination: NodeEditView(existing: nil)) {
                        Label("新增节点", systemImage: "plus.circle")
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("节点")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }

    private func nodeRow(_ profile: ServerProfile) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(profile.name)
                    .font(.system(size: 14, weight: .semibold))
                if connection.activeProfile?.id == profile.id {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.accentColor)
                }
                Spacer()
            }
            Text(profile.summary)
                .font(.system(size: 11))
                .foregroundColor(Color(UIColor.secondaryLabel))
                .lineLimit(1)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            connection.activate(profile.id)
        }
    }

    private func deleteProfiles(at offsets: IndexSet) {
        let targets = offsets.map { connection.profiles[$0] }
        for profile in targets {
            connection.delete(profile)
        }
    }
}
