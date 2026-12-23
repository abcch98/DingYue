# 订阅 (DingYue) — 苹果液态玻璃原生 iOS App

专为 iPhone 自签使用的原生 SwiftUI 订阅管理应用，界面简洁明了，内置原生系统本地通知（免费 Apple ID 自签即可在锁屏准时推送）。

## 核心功能
- **每月扣费总额 & 对应 App**：自动按月均折算并展示当月实扣金额与具体 App 清单
- **每年扣费总额**：全年累计金额、日均成本与月付/年付分布
- **12 个月扣费日历分布**：点击任意月份筛选该月所有扣费 App 与总额
- **三档扣费提醒**：支持 **提前 3 天**、**提前 1 天**、**扣费当天** 本地系统通知（默认每天 09:00，可自定义时间）
- **Apple Liquid Glass 液态玻璃界面**：iOS 26+ 自动启用原生 `.glassEffect()`，iOS 17–18 自动回退至高光毛玻璃材质，自动适配深浅色模式

---

## 方式一：无需 Mac，用 GitHub Actions 一键生成未签名 `.ipa`（推荐）
1. 将 `DingYue` 目录推送到你的 GitHub 仓库（公开或私有均可）。
2. 打开仓库的 **Actions** → 选择 **Build Unsigned IPA (订阅)** → 点击 **Run workflow**（或推送后自动触发）。
3. 约 2 分钟构建完成后，在构建页底部 **Artifacts** 下载 `DingYue-unsigned-ipa` 并解压得到 `DingYue-unsigned.ipa`。
4. 导入 **AltStore / SideStore / Sideloadly / 轻松签 / 全能签 / 巨魔 (TrollStore)** 自签安装到 iPhone 即可。

## 方式二：在 Mac 上用 Xcode 直接自签安装
```bash
brew install xcodegen
cd DingYue
xcodegen generate
open DingYue.xcodeproj
```
1. 在 Xcode 中选择 `DingYue` Target → **Signing & Capabilities** → 勾选 **Automatically manage signing**，选择你的免费 Apple ID（Personal Team），按需修改 `Bundle Identifier`（例如 `com.yourname.dingyue`）。
2. 连接 iPhone，点击左上角 **Run (⌘R)** 直接安装。
3. 首次打开若提示未受信任开发者，前往 iPhone **设置 → 通用 → VPN 与设备管理** 信任即可。
