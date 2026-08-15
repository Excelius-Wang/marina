# Marina

**A marina for your coding agents.**

你的 Claude Code 和 Codex 会话停在 MacBook 刘海里 —— 谁在跑、谁在等你、额度还剩多少、照这个速度什么时候撞线。

*[此处放 demo GIF]*

> **状态：未发布。** 暂时没有可安装的版本。想知道 v0.1 什么时候出，点个 star。

[English](README.md)

---

## 为什么还要再做一个

菜单栏里显示 agent 状态的工具已经有十来个了。它们大多有两个共同的毛病，Marina 就是冲着这两点做的。

**它们在猜，但不告诉你是在猜。** Agent 状态基本靠 tail 日志和进程启发式推断出来，这本身没问题 —— 直到推断错了，而你已经对着一个早就挂掉的会话盯了二十分钟的"运行中"。Marina 会标明每一个状态是怎么来的、上次确认是什么时候。不知道的时候就显示"状态未知"，不把猜测包装成事实。

**它们给你一个数字，但没说钱花哪儿了。** 一条"额度已用 78%"的进度条，不会告诉你是某个仓库里一次跑飞的重构吃掉了你半周的量。Marina 把 token 消耗归因到项目、会话和模型，保留 7 天和 30 天历史，阈值你自己定。

## 它做什么

- **刘海里的实时会话状态** —— 收起态用来余光扫一眼，展开态看细节。没有刘海的 Mac 上显示为顶部胶囊。
- **等你的排前面** —— 需要你输入或授权的会话置顶。点一下直接跳到对应的终端分屏，不是只把 App 唤到前台。
- **额度预测** —— 当前窗口用量，加上按当前速度什么时候撞线的预估。
- **成本归因** —— 输入 / 输出 / 缓存 token，按项目、会话、Provider、模型拆开看。
- **只在本地** —— 提示词、代码、会话记录都不出你的机器，磁盘上不存明文凭据。

## 支持的 Agent

| Agent | 状态 |
|---|---|
| Claude Code | v0.1 计划支持 |
| Codex CLI | v0.1 计划支持 |
| Codex App | 评估中 |

## 从源码构建

需要 macOS 14+、Xcode 16+ 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```bash
brew install xcodegen
git clone https://github.com/Excelius-Wang/marina.git
cd marina
xcodegen generate
open Marina.xcodeproj
```

`Marina.xcodeproj` 是生成产物，有意不提交进仓库。

## 许可证

MIT
