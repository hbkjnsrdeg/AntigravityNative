import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var connection: ConnectionManager

    var body: some View {
        TabView {
            SessionListView()
                .tabItem {
                    Label("会话", systemImage: "bubble.left.and.bubble.right")
                }

            BonjourScannerView()
                .tabItem {
                    Label("Bonjour", systemImage: "dot.radiowaves.left.and.right")
                }

            NodeListView()
                .tabItem {
                    Label("节点", systemImage: "server.rack")
                }
        }
        .accentColor(Color.accentColor)
    }
}
