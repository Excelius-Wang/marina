# Marina

**把 Coding Agent 和 AI 用量放进同一个 Mac 刘海。**

Marina 是一款开源的原生 macOS 工具，把开发者现在分开查看的两类信息收进同一个面板：

- Coding Agent 的实时会话、待处理事项和跳转入口；
- Codex、Claude 的额度、剩余用量和重置时间。

Marina 想用一个面板回答两个问题：哪个 Agent 正在等你，还有多少额度可用？

> **状态：pre-alpha。** Island 外壳和真实 Codex 额度链路已经可用。第一版 Codex CLI 会话监控已通过官方 Hooks 接入，正等待真实使用验证；Claude 集成和终端跳转还没有接入。

[English](README.md)

## 用起来是什么样

收起时，Marina 会显示最需要你处理的会话，并带上一条简洁的额度提示。

展开后，面板里有两个互相关联的视图：

- **会话**：显示哪些 Agent 正在工作、等待输入、请求授权、已经结束或暂时无法确认。跳回对应终端或 IDE 的能力还在计划中。
- **用量**：显示各个 Provider 当前和较长周期的用量窗口，包括剩余额度和重置时间。

以后还会支持直接在刘海里处理授权，以及回答 Agent 提出的问题。

## v0.1 先做到这些

- 使用 Swift 6、SwiftUI 和 AppKit 开发，支持 macOS 14+
- 在 MacBook 刘海中显示；没有刘海的 Mac 使用屏幕顶部胶囊
- 监控 Claude Code 和 Codex CLI 会话
- 需要处理的会话排在前面，点击可回到相关终端或 IDE
- 显示 Codex 和 Claude 的用量窗口、剩余额度和重置时间
- 数据过期或读取失败时，明确显示刷新时间和错误
- 所有数据留在本机，提示词和源码不上传

第一版暂不提供刘海内授权与问答、按会话统计成本、用量预测、远程会话和大量 Provider 适配。等核心体验跑稳后，再逐步补上这些能力。

## 从源码构建

需要 macOS 14 或更高版本，以及 Xcode 16 或更高版本。查看真实 Codex 用量还需要安装较新的 Codex CLI，并已使用 ChatGPT 账号登录；会话监控需要 Codex CLI 支持 Hooks。

```sh
xcodebuild -project Marina.xcodeproj -scheme Marina -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath .build/xcode build
open .build/xcode/Build/Products/Debug/Marina.app
```

运行 Swift Package 测试：

```sh
swift test --package-path Packages/MarinaKit
```

启动 Marina 后，会话监控默认不会改动 Codex 配置，需要手动启用：

1. 打开 Marina 的菜单栏菜单，选择 **Enable Codex Sessions…**。
2. 在当前 Codex 会话中运行 `/hooks`，检查并信任 Marina 添加的 6 个处理器。
3. 发送下一条消息，Marina 会跟随显示工作、等待、请求授权和结束状态。

当前 App 通过 Codex 官方的本机 `codex app-server` 接口读取额度，通过用户级 Hooks 观察会话。Marina 不读取或保存 Codex 凭证。Hook 数据进入本地 IPC 前只保留会话状态所需的元数据，提示词、回复、转录文件路径以及工具输入输出会被直接丢弃。Claude 会话和用量暂未接入。

## 独立开发

Marina 按照自己的产品目标独立设计和实现。集成边界与进程安全处理参考了成熟开源工具的实践，但领域模型、产品行为和视觉设计都由 Marina 自己维护。相关参考与许可证说明记录在下方。

## 许可证

[GNU GPL v3.0 only（`GPL-3.0-only`）](LICENSE)

采用的开源参考及相应许可证说明见 [第三方声明](THIRD_PARTY_NOTICES.md)。
