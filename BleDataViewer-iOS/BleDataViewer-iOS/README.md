# BLE 数据查看器（iOS 版）

接收 nRF52840 血氧仪/制氧机通过 BLE 发送的 46 字节协议帧，实时显示 10 路波形、保存 CSV。功能与安卓版完全一致。

- 服务 UUID: `0000ffe0-0000-1000-8000-00805f9b34fb`
- 通知特征 UUID: `0000ffe4-0000-1000-8000-00805f9b34fb`
- 广播名过滤（前缀匹配，忽略大小写）: `yuwell bo-yx50`、`hyx506`
- 帧格式: `0xAA 0xFF 0xF1 0x28` + 40 字节小端 float × 10 + sumcheck + addcheck

## 功能

- BLE 扫描（支持"只看目标设备 / 显示全部"切换）、连接
- 10 路波形实时显示（自动缩放 + 网格线，同安卓版）
- 波形颜色可调整（14 色色板，自动保存，重启不丢失）
- 通道页选择要显示的波形、清空波形数据
- CSV 保存（`Documents/BleData/BLE_Data_时间戳.csv`，可在 iPhone「文件」App 中查看/导出）
- 断线自动重连（2 秒重试；设备重启后自动重新发现服务并恢复通知订阅；蓝牙关闭时自动停止）

## 目录结构

```
BleDataViewer-iOS/
├── project.yml                  # XcodeGen 工程配置（自动生成 .xcodeproj）
├── BleDataViewer/
│   ├── BleDataViewerApp.swift   # App 入口
│   ├── Models/                  # 协议解析 + 数据模型 + 颜色工具
│   ├── BLE/BleManager.swift     # CoreBluetooth 扫描/连接/自动重连
│   ├── Storage/DataSaver.swift  # CSV 保存
│   ├── ViewModels/              # 状态管理 + 颜色持久化
│   └── Views/                   # SwiftUI 界面（波形/数据/通道/扫描/颜色）
└── .github/workflows/build-ios.yml   # 云编译出 IPA
```

---

# 第一步：云端编译出 IPA（需要 GitHub 账号，免费）

Windows 无法本地编译 iOS App，所以用 GitHub Actions 的免费 macOS 云机器编译：

1. **打开 GitHub**（https://github.com）→ 右上角 **+** → **New repository**，随便起个名字（如 `BleDataViewer-iOS`），选 Public 或 Private 都行，**不要**勾选任何初始化选项，点 **Create repository**
2. **上传代码**（两种方式任选）：
   - 网页上传：仓库页面 → **Add file** → **Upload files** → 把本目录内的**所有文件和文件夹**（含 `.github`、`project.yml`、`BleDataViewer/` 文件夹）拖进去 → Commit changes
   - 命令行上传：
     ```
     git init
     git add .
     git commit -m "iOS BLE data viewer"
     git branch -M main
     git remote add origin https://github.com/你的用户名/BleDataViewer-iOS.git
     git push -u origin main
     ```
3. 上传后，进入仓库 **Actions** 标签页 → 左侧点 **Build iOS IPA** → 右侧 **Run workflow** 按钮 → 绿色 **Run workflow** 确认
4. 等 5~10 分钟，工作流跑完出现绿色 ✅ → 点进这次运行，底部 **Artifacts** 区域会有一个 **BleDataViewer-unsigned-ipa** 压缩包 → 点击下载
5. 解压得到 `BleDataViewer-unsigned.ipa`

> 之后每次代码有更新，push 或重新 Run workflow 即可再次出包。

# 第二步：装进 iPhone（需要 iPhone + 数据线 + 免费 Apple ID）

iOS 不签名无法安装，用 Sideloadly 免费签名（7 天有效期，到期重新签一次即可）：

1. **电脑安装 Sideloadly**：官网 https://sideloadly.io/ 下载 Windows 版并安装（若被杀软误报，属于误报，添加信任即可）
2. **iPhone 连电脑**：数据线连接，iPhone 上若提示"信任此电脑"点信任
3. 打开 Sideloadly：
   - **Apple ID** 填你的免费 Apple ID
   - 把 `BleDataViewer-unsigned.ipa` 拖进 Sideloadly 窗口
   - 点击 **Start**，按提示输入 Apple ID 密码（首次会要求两步验证码，如无安全担忧也可在 Apple 官网生成"App 专用密码"来填）
4. 等进度条走完，iPhone 上出现 **BLE数据查看器** App
5. **首次打开前必须信任证书**：
   iPhone → **设置** → **通用** → **VPN 与设备管理** → 找到你的 Apple ID 那一项 → 点 **信任** → 确认
6. 打开 App → 第一次会弹蓝牙权限请求 → **允许**（如果不小心拒绝，去 设置 > 隐私与安全性 > 蓝牙 里打开）

## 常见问题

| 问题 | 解决办法 |
|---|---|
| 装完后 7 天到期打不开 | 重新连接电脑，用 Sideloadly 再签一次（不用重新编译） |
| Sideloadly 报错 "no matching provisioning" | 换一根数据线 / 换 USB 口；确认 iPhone 解锁状态 |
| 装了 App 蓝牙连不上 | 确认设备已开机；设置 > 隐私与安全性 > 蓝牙 里允许本 App |
| 扫描不到设备 | 点右上角放大镜重新扫描；打开"显示全部"确认设备在广播；广播名需以 yuwell bo-yx50 或 hyx506 开头 |
| CSV 文件在哪 | iPhone「文件」App → 我的 iPhone → BleDataViewer → BleData 文件夹 |
| 想改代码重新出包 | 改完 push 到 GitHub，Actions 重新 Run workflow |

## 本地开发（有 Mac 时）

```bash
brew install xcodegen
xcodegen generate
open BleDataViewer.xcodeproj
```
然后在 Xcode 里选择自己的开发者账号（Signing & Capabilities → Team）直接 Run 到真机，无需 Sideloadly。
