import SwiftUI

/// 主界面：三个 Tab（波形 / 数据 / 通道）
struct MainView: View {
    var body: some View {
        TabView {
            WaveformView()
                .tabItem { Label("波形", systemImage: "waveform.path.ecg") }
            DataView()
                .tabItem { Label("数据", systemImage: "list.number") }
            ChannelsView()
                .tabItem { Label("通道", systemImage: "square.grid.2x2") }
        }
    }
}

/// 波形页：状态栏 + 所有选中通道的波形卡片
struct WaveformView: View {
    @EnvironmentObject var viewModel: BleViewModel
    @State private var showScanner = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    StatusBarView()
                    if viewModel.waveformData.isEmpty {
                        Text("暂无数据，连接设备后查看波形")
                            .foregroundColor(.secondary)
                            .padding(.top, 60)
                    } else {
                        ForEach(viewModel.selectedChannels.sorted(), id: \.self) { channelIndex in
                            if let points = viewModel.waveformData[channelIndex], !points.isEmpty {
                                WaveformCardView(
                                    channelIndex: channelIndex,
                                    points: points,
                                    color: viewModel.channelColors[safe: channelIndex]
                                        ?? SwData.defaultColors[channelIndex]
                                )
                            }
                        }
                    }
                }
                .padding(8)
            }
            .navigationTitle("BLE 数据查看器")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showScanner = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                }
            }
            .sheet(isPresented: $showScanner) {
                ScanView()
            }
        }
    }
}

/// 顶部状态卡片：连接状态 / 帧计数 / 保存开关 / 错误提示
struct StatusBarView: View {
    @EnvironmentObject var viewModel: BleViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                statusDot
                Text(viewModel.connectionStateText)
                    .font(.subheadline)
                Spacer()
                Button(viewModel.isSaving ? "停止保存" : "开始保存") {
                    viewModel.toggleSaving()
                }
                .font(.caption.bold())
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(viewModel.isSaving ? Color.red : Color.accentColor)
                .foregroundColor(.white)
                .clipShape(Capsule())
            }
            HStack {
                Text("帧: \(viewModel.bleManager.rawFrameCount)")
                Spacer()
                Text("解析错误: \(viewModel.bleManager.parseErrorCount)")
            }
            .font(.caption)
            .foregroundColor(.secondary)
            if let file = viewModel.currentSaveFile {
                Text("保存: \(file)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            if let error = viewModel.bleManager.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
                    .lineLimit(3)
            }
        }
        .padding(10)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var statusDot: some View {
        Circle()
            .fill(statusColor)
            .frame(width: 10, height: 10)
    }

    private var statusColor: Color {
        if viewModel.bleManager.reconnecting { return .orange }
        switch viewModel.bleManager.connectionState {
        case .connected: return .green
        case .connecting: return .yellow
        case .disconnected: return .gray
        }
    }
}

/// 单路波形卡片：颜色圆点(点击换色) + 通道名 + 当前值 + Canvas 波形
struct WaveformCardView: View {
    let channelIndex: Int
    let points: [WavePoint]
    let color: Color

    @EnvironmentObject var viewModel: BleViewModel
    @State private var showColorPicker = false

    private var channelName: String {
        SwData.channelNames[safe: channelIndex] ?? "通道 \(channelIndex)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // 标题行：颜色圆点(点击换色) + 通道名 + 🎨
            Button {
                showColorPicker = true
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(color)
                        .frame(width: 16, height: 16)
                    Text(channelName)
                        .font(.subheadline.bold())
                        .foregroundColor(color)
                    Spacer()
                    Text("🎨")
                        .font(.caption)
                }
            }
            .buttonStyle(.plain)

            Text("Current: \(points.last?.value.formatted4 ?? "N/A")")
                .font(.caption)

            WaveformCanvas(points: points, color: color)
                .frame(height: 150)
        }
        .padding(8)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .sheet(isPresented: $showColorPicker) {
            ColorPickerSheet(channelName: channelName, currentColor: color) { newColor in
                viewModel.setChannelColor(index: channelIndex, color: newColor)
            }
        }
    }
}

/// Canvas 波形绘制：网格线 + 自动缩放波形 + Y 轴标签（与安卓版 WaveformCard 一致）
struct WaveformCanvas: View {
    let points: [WavePoint]
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard points.count >= 2 else { return }
            let padding: CGFloat = 20
            let width = size.width
            let height = size.height
            let usableW = width - padding * 2
            let usableH = height - padding * 2

            let values = points.map { $0.value }
            var minVal = values.min() ?? 0
            var maxVal = values.max() ?? 1
            if abs(maxVal - minVal) < 0.0001 {
                maxVal = minVal + 1
            }
            let range = maxVal - minVal

            // 网格线
            var gridPath = Path()
            for i in 0...4 {
                let y = padding + usableH * CGFloat(i) / 4
                gridPath.move(to: CGPoint(x: padding, y: y))
                gridPath.addLine(to: CGPoint(x: width - padding, y: y))
            }
            for i in 0...5 {
                let x = padding + usableW * CGFloat(i) / 5
                gridPath.move(to: CGPoint(x: x, y: padding))
                gridPath.addLine(to: CGPoint(x: x, y: height - padding))
            }
            context.stroke(gridPath, with: .color(.gray.opacity(0.3)), lineWidth: 1)

            // 波形路径
            var wavePath = Path()
            for (index, point) in points.enumerated() {
                let x = padding + usableW * CGFloat(index) / CGFloat(max(points.count - 1, 1))
                let y = height - padding - usableH * CGFloat((point.value - minVal) / range)
                if index == 0 {
                    wavePath.move(to: CGPoint(x: x, y: y))
                } else {
                    wavePath.addLine(to: CGPoint(x: x, y: y))
                }
            }
            context.stroke(wavePath, with: .color(color), lineWidth: 2)

            // Y 轴标签
            context.draw(Text(String(format: "%.2f", maxVal))
                            .font(.system(size: 10))
                            .foregroundColor(.gray),
                         at: CGPoint(x: 2, y: padding - 8),
                         anchor: .topLeading)
            context.draw(Text(String(format: "%.2f", minVal))
                            .font(.system(size: 10))
                            .foregroundColor(.gray),
                         at: CGPoint(x: 2, y: height - padding - 8),
                         anchor: .topLeading)
        }
    }
}
