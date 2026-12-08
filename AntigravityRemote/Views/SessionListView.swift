import SwiftUI
import UIKit

struct SessionListView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @StateObject private var viewModel = SessionsViewModel()
    @State private var showNewSession: Bool = false

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                StatusBarView()

                List {
                    if let error = viewModel.errorText {
                        Section {
                            Text(error)
                                .font(.footnote)
                                .foregroundColor(.red)
                        }
                    }

                    if viewModel.sessions.isEmpty && !viewModel.isLoading {
                        Section {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("暂无远程会话")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("点击右上角 + 新建，或在节点页确认地址与 Token 后下拉刷新。")
                                    .font(.footnote)
                                    .foregroundColor(Color(UIColor.secondaryLabel))
                            }
                            .padding(.vertical, 8)
                        }
                    }

                    ForEach(viewModel.sessions) { session in
                        Section {
                            NavigationLink(destination: SessionChatView(session: session)) {
                                sessionRow(session)
                            }
                        }
                    }
                }
                .listStyle(InsetGroupedListStyle())
                .refreshable {
                    await viewModel.refresh(connection: connection)
                }
            }
            .navigationTitle("会话")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        showNewSession = true
                    }) {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showNewSession) {
                NewSessionView(onCreate: { title, workspace in
                    Task {
                        _ = await viewModel.createSession(connection: connection,
                                                          title: title,
                                                          workspace: workspace)
                    }
                })
            }
            .onAppear {
                Task {
                    await viewModel.refresh(connection: connection)
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func sessionRow(_ session: SessionSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(session.title)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                StatusBadge(status: session.status)
                Spacer()
                Text(session.updatedAtDisplay)
                    .font(.system(size: 10))
                    .foregroundColor(Color(UIColor.secondaryLabel))
            }
            Text(session.subtitle)
                .font(.system(size: 11))
                .foregroundColor(Color(UIColor.secondaryLabel))
                .lineLimit(2)
        }
        .padding(.vertical, 4)
    }
}
