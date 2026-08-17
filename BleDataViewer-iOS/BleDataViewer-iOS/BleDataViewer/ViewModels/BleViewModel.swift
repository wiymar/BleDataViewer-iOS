import Combine
import Foundation
import SwiftUI

/// 全局状态管理：桥接 BleManager / DataSaver / 波形数据 / 颜色持久化
final class BleViewModel: ObservableObject {

    let bleManager = BleManager()
    private let dataSaver = DataSaver()
    private var cancellables = Set<AnyCancellable>()

    // 保存开关
    @Published var isSaving = false
    // 显示波形通道集合（默认全选）
    @Published var selectedChannels: Set<Int> = Set(0..<10)
    // 波形历史数据：通道 -> 数据点
    @Published var waveformData: [Int: [WavePoint]] = [:]
    // 每路波形颜色（用户可调整，UserDefaults 持久化）
    @Published var channelColors: [Color] = SwData.defaultColors

    private let maxPointsPerChannel = 1000
    private let colorKeyPrefix = "channel_color_"

    init() {
        // 读取持久化的颜色
        let defaults = UserDefaults.standard
        var colors = SwData.defaultColors
        for i in 0..<colors.count {
            let key = "\(colorKeyPrefix)\(i)"
            if defaults.object(forKey: key) != nil {
                colors[i] = Color(rgbUInt32: UInt32(defaults.integer(forKey: key)))
            }
        }
        channelColors = colors

        // 订阅 BLE 数据：保存 + 更新波形
        bleManager.$receivedData
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] data in
                guard let self = self else { return }
                if self.isSaving {
                    self.dataSaver.addData(data)
                }
                self.updateWaveform(data)
            }
            .store(in: &cancellables)
    }

    // MARK: - 颜色

    /// 修改某一路波形的颜色并持久化
    func setChannelColor(index: Int, color: Color) {
        guard index < channelColors.count, channelColors[index] != color else { return }
        var colors = channelColors
        colors[index] = color
        channelColors = colors
        UserDefaults.standard.set(Int(color.rgbUInt32), forKey: "\(colorKeyPrefix)\(index)")
    }

    // MARK: - 波形

    private func updateWaveform(_ data: SwData) {
        let timestamp = Date().timeIntervalSince1970
        var updated = waveformData
        for (index, value) in data.values.enumerated() {
            var points = updated[index] ?? []
            points.append(WavePoint(timestamp: timestamp, value: value))
            if points.count > maxPointsPerChannel {
                points.removeFirst()
            }
            updated[index] = points
        }
        waveformData = updated
    }

    func clearWaveform() {
        waveformData = [:]
    }

    // MARK: - 保存

    func toggleSaving() {
        if isSaving {
            dataSaver.stopSaving()
            isSaving = false
        } else {
            let ok = dataSaver.startSaving()
            isSaving = ok
        }
    }

    var currentSaveFile: String? {
        dataSaver.currentFileURL?.lastPathComponent
    }

    // MARK: - 通道选择

    func toggleChannel(_ index: Int) {
        var channels = selectedChannels
        if channels.contains(index) {
            // 至少保留一路
            if channels.count > 1 { channels.remove(index) }
        } else {
            channels.insert(index)
        }
        selectedChannels = channels
    }

    // MARK: - 状态文本

    var connectionStateText: String {
        if bleManager.reconnecting { return "已断开，自动重连中..." }
        switch bleManager.connectionState {
        case .connected: return "已连接"
        case .connecting: return "连接中..."
        case .disconnected: return "未连接"
        }
    }
}
