import Foundation

/// 解析 nRF52840 发送的协议帧（与安卓版逻辑完全一致）
/// 帧格式:
/// [0]    = 0xAA (帧头)
/// [1]    = 0xFF (目标地址)
/// [2]    = 0xF1 (功能码)
/// [3]    = 40   (数据长度)
/// [4..43] = 10 个 float (40 字节, 小端模式)
/// [44]   = sumcheck
/// [45]   = addcheck
enum ProtocolParser {
    static let frameHead: UInt8 = 0xAA
    static let frameAddr: UInt8 = 0xFF
    static let frameID: UInt8 = 0xF1
    static let frameDataLen = 40
    static let frameTotalLen = 46

    struct ParseResult {
        let data: SwData?
        let valid: Bool
        let errorMsg: String?
    }

    static func parseFrame(_ buffer: [UInt8]) -> ParseResult {
        guard buffer.count >= frameTotalLen else {
            return ParseResult(data: nil, valid: false, errorMsg: "Frame too short: \(buffer.count) bytes")
        }
        guard buffer[0] == frameHead else {
            return ParseResult(data: nil, valid: false, errorMsg: "Invalid frame head: 0x\(String(buffer[0], radix: 16))")
        }
        guard buffer[1] == frameAddr else {
            return ParseResult(data: nil, valid: false, errorMsg: "Invalid frame addr: 0x\(String(buffer[1], radix: 16))")
        }
        guard buffer[2] == frameID else {
            return ParseResult(data: nil, valid: false, errorMsg: "Invalid frame ID: 0x\(String(buffer[2], radix: 16))")
        }
        guard Int(buffer[3]) == frameDataLen else {
            return ParseResult(data: nil, valid: false, errorMsg: "Invalid data len: \(buffer[3])")
        }

        // 校验 checksum
        let sumcheck = Int(buffer[44])
        let addcheck = Int(buffer[45])
        var calcSum = 0
        var calcAdd = 0
        for i in 0..<44 {
            calcSum += Int(buffer[i])
            calcAdd += calcSum
        }
        calcSum &= 0xFF
        calcAdd &= 0xFF
        guard calcSum == sumcheck else {
            return ParseResult(data: nil, valid: false, errorMsg: "Sumcheck mismatch: calc=\(calcSum), recv=\(sumcheck)")
        }
        guard calcAdd == addcheck else {
            return ParseResult(data: nil, valid: false, errorMsg: "Addcheck mismatch: calc=\(calcAdd), recv=\(addcheck)")
        }

        // 解析 10 个 float（小端）
        let data = SwData(
            n1: floatLE(buffer, 4),   // RRNT - 实时R值
            n2: floatLE(buffer, 8),   // SPO2_VALUE - 血氧
            n3: floatLE(buffer, 12),  // RDY_DIV8 - 红光滤波
            n4: floatLE(buffer, 16),  // IRY_DIV8 - 红外滤波
            n5: floatLE(buffer, 20),  // RD_DC1_curr - 红光原始
            n6: floatLE(buffer, 24),  // RD_MIN_N1_curr - 脉率
            n7: floatLE(buffer, 28),  // RED_adc - 红光峰值DC
            n8: floatLE(buffer, 32),  // IR_adc - 红光电流
            n9: floatLE(buffer, 36),  // amb_base - 红光灌注
            n10: floatLE(buffer, 40)  // AMB_adc - 红外原始
        )
        return ParseResult(data: data, valid: true, errorMsg: nil)
    }

    /// 读取小端 4 字节为 Float
    static func floatLE(_ bytes: [UInt8], _ offset: Int) -> Float {
        let raw = UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
        return Float(bitPattern: raw)
    }

    /// 从累积缓冲区中提取完整帧（带帧头查找与垃圾数据清理）
    /// - Parameter buffer: 累积的接收缓冲区（inout，消费掉的帧会被移除）
    /// - Returns: 解析结果列表
    static func extractFrames(from buffer: inout [UInt8]) -> [ParseResult] {
        var results: [ParseResult] = []
        while buffer.count >= frameTotalLen {
            // 查找帧头
            guard let headIndex = buffer.firstIndex(of: frameHead) else {
                // 没有帧头，清空缓冲区
                buffer.removeAll()
                break
            }
            if headIndex > 0 {
                // 丢弃帧头前的垃圾数据
                buffer.removeFirst(headIndex)
            }
            guard buffer.count >= frameTotalLen else { break }

            let frame = Array(buffer[0..<frameTotalLen])
            results.append(parseFrame(frame))
            // 移除已解析的数据（无论校验是否通过都消费 46 字节，与安卓一致）
            buffer.removeFirst(frameTotalLen)
        }
        return results
    }
}
