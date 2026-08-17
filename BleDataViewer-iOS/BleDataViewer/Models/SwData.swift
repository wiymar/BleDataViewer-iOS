import Foundation
import SwiftUI
import UIKit

/// 10 路数据，对应 C 结构体 SW_Data
struct SwData {
    let n1: Float   // RRNT - 实时R值
    let n2: Float   // SPO2_VALUE - 血氧
    let n3: Float   // RDY_DIV8 - 红光滤波
    let n4: Float   // IRY_DIV8 - 红外滤波
    let n5: Float   // RD_DC1_curr - 红光原始
    let n6: Float   // RD_MIN_N1_curr - 脉率
    let n7: Float   // RED_adc - 红光峰值DC
    let n8: Float   // IR_adc - 红光电流
    let n9: Float   // amb_base - 红光灌注
    let n10: Float  // AMB_adc - 红外原始

    var values: [Float] { [n1, n2, n3, n4, n5, n6, n7, n8, n9, n10] }

    static let channelNames: [String] = [
        "R值(RRNT)",
        "血氧(SPO2)",
        "红光滤波(RD)",
        "红外滤波(IR)",
        "红光原始(RD_DC)",
        "脉率(RD_MIN)",
        "红光峰值(RED_adc)",
        "红光电流(IR_adc)",
        "红光灌注(amb)",
        "红外原始(AMB_adc)"
    ]

    /// 默认 10 路颜色（与安卓版一致）
    static let defaultColors: [Color] = [
        Color(red: 0xE5 / 255.0, green: 0x39 / 255.0, blue: 0x35 / 255.0), // 红
        Color(red: 0x1E / 255.0, green: 0x88 / 255.0, blue: 0xE5 / 255.0), // 蓝
        Color(red: 0x43 / 255.0, green: 0xA0 / 255.0, blue: 0x47 / 255.0), // 绿
        Color(red: 0xFB / 255.0, green: 0x8C / 255.0, blue: 0x00 / 255.0), // 橙
        Color(red: 0x8E / 255.0, green: 0x24 / 255.0, blue: 0xAA / 255.0), // 紫
        Color(red: 0x00 / 255.0, green: 0xAC / 255.0, blue: 0xC1 / 255.0), // 青
        Color(red: 0xFD / 255.0, green: 0xD8 / 255.0, blue: 0x35 / 255.0), // 黄
        Color(red: 0x6D / 255.0, green: 0x4C / 255.0, blue: 0x41 / 255.0), // 棕
        Color(red: 0x39 / 255.0, green: 0x49 / 255.0, blue: 0xAB / 255.0), // 靛蓝
        Color(red: 0xD8 / 255.0, green: 0x1B / 255.0, blue: 0x60 / 255.0)  // 粉
    ]

    /// 预设 14 色色板（供颜色选择器使用，与安卓版一致）
    static let presetColors: [Color] = [
        Color(red: 0xE5 / 255.0, green: 0x39 / 255.0, blue: 0x35 / 255.0), // 红
        Color(red: 0xFF / 255.0, green: 0x70 / 255.0, blue: 0x43 / 255.0), // 深橙
        Color(red: 0xFB / 255.0, green: 0x8C / 255.0, blue: 0x00 / 255.0), // 橙
        Color(red: 0xFD / 255.0, green: 0xD8 / 255.0, blue: 0x35 / 255.0), // 黄
        Color(red: 0x43 / 255.0, green: 0xA0 / 255.0, blue: 0x47 / 255.0), // 绿
        Color(red: 0x00 / 255.0, green: 0x89 / 255.0, blue: 0x7B / 255.0), // 青绿
        Color(red: 0x00 / 255.0, green: 0xAC / 255.0, blue: 0xC1 / 255.0), // 青
        Color(red: 0x1E / 255.0, green: 0x88 / 255.0, blue: 0xE5 / 255.0), // 蓝
        Color(red: 0x39 / 255.0, green: 0x49 / 255.0, blue: 0xAB / 255.0), // 靛蓝
        Color(red: 0x8E / 255.0, green: 0x24 / 255.0, blue: 0xAA / 255.0), // 紫
        Color(red: 0xD8 / 255.0, green: 0x1B / 255.0, blue: 0x60 / 255.0), // 粉
        Color(red: 0x6D / 255.0, green: 0x4C / 255.0, blue: 0x41 / 255.0), // 棕
        Color(red: 0x75 / 255.0, green: 0x75 / 255.0, blue: 0x75 / 255.0), // 灰
        Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x00 / 255.0)  // 黑
    ]
}

/// 波形数据点
struct WavePoint {
    let timestamp: TimeInterval
    let value: Float
}

// MARK: - 便捷扩展

extension Color {
    /// 转为 0xRRGGBB 整数（用于 UserDefaults 持久化）
    var rgbUInt32: UInt32 {
        let uiColor = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        let rv = UInt32(max(0, min(1, r)) * 255)
        let gv = UInt32(max(0, min(1, g)) * 255)
        let bv = UInt32(max(0, min(1, b)) * 255)
        return (rv << 16) | (gv << 8) | bv
    }

    /// 从 0xRRGGBB 整数创建颜色
    init(rgbUInt32 value: UInt32) {
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

extension Float {
    /// 4 位小数显示（波形卡当前值）
    var formatted4: String { String(format: "%.4f", self) }
}

extension Collection {
    /// 安全下标访问
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
