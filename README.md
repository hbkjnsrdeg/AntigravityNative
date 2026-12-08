# AntigravityRemote (Native)

Antigravity（agy）远程连接协议的 **100% 纯原生 iOS 15+ SwiftUI 客户端**。无 WebView、无 Safari 套壳、无网页桥接：会话列表、流式对话、思考过程、工具调用、审批卡片、代码 Diff、节点配置与 Bonjour 扫描全部由 SwiftUI + URLSession + URLSessionWebSocketTask + Network + Security 原生实现。

产物为**未签名 IPA**，面向 TrollStore（巨魔）/ iOS 15.0+。

---

## 一、能力清单

| 模块 | 实现 |
|---|---|
| 传输 | URLSession (async/await) + URLSessionWebSocketTask，双通道自动切换 |
| 节点 | ServerProfile：名称 / LAN URL / Relay URL / REST 前缀 / WS 路径 / 健康检查路径 / 自签信任 |
| 凭据 | Bearer Token 存 iOS Keychain（kSecClassGenericPassword，AfterFirstUnlock） |
| 网络 | NWPathMonitor 监听 Wi-Fi / 有线 / 蜂窝 / 断网；蜂窝跳过 LAN 探测 |
| 探测 | 2 秒短超时健康检查，接受 100~499，记录 RTT；10/15/30/60 秒定时探测 |
| 故障转移 | 请求失败 / WebSocket 断连自动重选通道；回到局域网自动切回 LAN |
| 会话 | GET/POST /api/sessions，状态 idle / running / waiting_approval / errored |
| 消息 | GET/POST /api/sessions/{id}/messages，正文 + 思考 + 工具调用 + 审批 |
| 控制 | POST /api/sessions/{id}/cancel 中断远端 Agent |
| 审批 | POST /api/sessions/{id}/approvals/{approvalId}，approved true/false |
| Diff | GET /api/sessions/{id}/diff，按文件折叠，+ 绿 / - 红 / @@ 蓝 |
| 实时 | WS /ws/sessions/{id}，事件 text_delta / thinking_delta / tool_start / tool_output / tool_end / approval_required / status_changed / done / error |
| 发现 | Bonjour 扫描 _antigravity/_http/_https，inet_ntop 解析 IPv4 优先 |
| 渲染 | AttributedString(markdown:) 原生 Markdown，无第三方库 |

---

## 二、iOS 15 兼容策略

禁用（全部为 iOS 16/17 API）：

- NavigationStack / NavigationSplitView / NavigationPath
- Grid / GridRow / ShareLink / presentationDetents
- @Observable / @Bindable
- onChange(of:) 双参数闭包
- foregroundStyle(...)
- TextField(axis: .vertical)
- scrollContentBackground / ContentUnavailableView

替代：NavigationView + navigationViewStyle(.stack)、ObservableObject + @Published + @StateObject、单参数 onChange、foregroundColor、RoundedBorderTextFieldStyle。

---

## 三、目录结构

~~~
AntigravityRemote/
├── project.yml
├── .gitignore
├── README.md
├── .github/workflows/build-ipa.yml
└── AntigravityRemote/
    ├── Info.plist
    ├── Assets.xcassets/
    │   ├── Contents.json
    │   ├── AccentColor.colorset/Contents.json
    │   ├── AppIcon.appiconset/Contents.json
    │   └── LaunchBackground.colorset/Contents.json
    ├── App/
    │   ├── AntigravityRemoteApp.swift
    │   └── RootTabView.swift
    ├── Models/
    │   ├── ConnectionMode.swift
    │   ├── DiscoveredService.swift
    │   ├── DiffModels.swift
    │   ├── ServerProfile.swift
    │   ├── SessionModels.swift
    │   └── StreamEvent.swift
    ├── Services/
    │   ├── AntigravityAPIClient.swift
    │   ├── BonjourScanner.swift
    │   ├── ConnectionManager.swift
    │   ├── JSONCoding.swift
    │   ├── KeychainStore.swift
    │   ├── ProbeService.swift
    │   ├── SessionStreamClient.swift
    │   └── TLSTrustDelegate.swift
    ├── ViewModels/
    │   ├── ChatViewModel.swift
    │   └── SessionsViewModel.swift
    └── Views/
        ├── BonjourScannerView.swift
        ├── Components.swift
        ├── DiffInspectorView.swift
        ├── MessageViews.swift
        ├── NewSessionView.swift
        ├── NodeEditView.swift
        ├── NodeListView.swift
        ├── SessionChatView.swift
        ├── SessionListView.swift
        └── StatusBarView.swift
~~~

---

## 四、协议契约

REST 基址 = BaseURL + REST 前缀（默认 /api）

~~~text
GET    /api/sessions
POST   /api/sessions                      { title, workspace }
GET    /api/sessions/{id}/messages
POST   /api/sessions/{id}/messages        { text }
POST   /api/sessions/{id}/cancel          {}
POST   /api/sessions/{id}/approvals/{aid} { approved, comment? }
GET    /api/sessions/{id}/diff
WS     /ws/sessions/{id}                  Authorization: Bearer <token>
~~~

WebSocket 事件（JSON，一行一事件）：

~~~json
{"type":"text_delta","block_id":"b1","text":"..."}
{"type":"thinking_delta","block_id":"b2","text":"..."}
{"type":"tool_start","block_id":"b3","tool_name":"bash","tool_input":"ls -la"}
{"type":"tool_output","block_id":"b3","tool_output":"..."}
{"type":"tool_end","block_id":"b3","status":"succeeded"}
{"type":"approval_required","approval_id":"a1","command":"rm -rf build"}
{"type":"status_changed","status":"running"}
{"type":"done"}
{"type":"error","message":"..."}
~~~

所有字段均使用宽松解码：snake_case 自动转 camelCase，数字/布尔/字符串互转，缺字段不崩。

---

## 五、本地构建（macOS）

~~~bash
brew install xcodegen
xcodegen generate
xcodebuild -project AntigravityRemote.xcodeproj -scheme AntigravityRemote \
  -configuration Release -sdk iphoneos -destination "generic/platform=iOS" \
  -derivedDataPath build ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO AD_HOC_CODE_SIGNING_ALLOWED=NO build
~~~

打包 IPA：

~~~bash
APP=build/Build/Products/Release-iphoneos/AntigravityRemote.app
rm -rf Payload && mkdir Payload && cp -R "$APP" Payload/
zip -qry AntigravityRemote-iOS15-TrollStore-Unsigned.ipa Payload
~~~

---

## 六、GitHub Actions

触发：push main / v* 标签、pull_request、workflow_dispatch。Runner：macos-15。
流程：checkout → brew install xcodegen → xcodegen generate → xcodebuild（Release / iphoneos / generic，全签名关闭）→ 校验未签名 → Payload 打包 → upload-artifact → v* 标签自动 Release。

产物：AntigravityRemote-iOS15-TrollStore-Unsigned.ipa

---

## 七、TrollStore 安装

1. 下载 Actions artifact 或 Release 里的 ipa
2. 传到设备（AirDrop / 文件 App / 局域网）
3. 文件 App 分享 ipa → TrollStore → Install
4. 首次启动允许「本地网络」（否则 Bonjour 与 LAN 探测不可用）
5. 节点页填写 LAN 地址与 Bearer Token → 会话页下拉刷新

---

## 八、已知限制

- 未实现文件上传 / 下载接管
- 未实现多窗口并行会话（单 WebSocket 订阅）
- 富文本仅支持 inline Markdown（iOS 15 AttributedString 限制）
- 未做 iPad 分屏专项适配

## 九、许可

仅供学习与自用。
