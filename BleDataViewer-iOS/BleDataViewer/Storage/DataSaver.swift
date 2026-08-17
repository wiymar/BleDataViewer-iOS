import Foundation

/// CSV 数据保存：写入 Documents/BleData/BLE_Data_yyyy-MM-dd_HH-mm-ss.csv
/// 表头与安卓版一致: Timestamp,Millis,10路通道名
/// 文件会出现在 iOS「文件」App 的「我的 iPhone > BleDataViewer > BleData」中
final class DataSaver {

    private let dateFormatter = DateFormatter()
    private let timestampFormatter = DateFormatter()
    private var fileHandle: FileHandle?
    private(set) var currentFileURL: URL?
    private(set) var isSaving = false

    private var pendingLines: [String] = []
    private let flushThreshold = 100
    private let writeQueue = DispatchQueue(label: "com.example.bledataviewer.datasaver")
    private let keepFileCount = 10

    private var dataDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("BleData", isDirectory: true)
    }

    init() {
        dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        timestampFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    }

    @discardableResult
    func startSaving() -> Bool {
        guard !isSaving else { return true }
        do {
            try FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
            let fileName = "BLE_Data_" + dateFormatter.string(from: Date()) + ".csv"
            let url = dataDir.appendingPathComponent(fileName)
            FileManager.default.createFile(atPath: url.path, contents: nil)
            fileHandle = try FileHandle(forWritingTo: url)

            // 写入 CSV 表头
            var header = "Timestamp,Millis,"
            header += SwData.channelNames.joined(separator: ",")
            header += "\n"
            fileHandle?.write(Data(header.utf8))

            currentFileURL = url
            isSaving = true
            return true
        } catch {
            isSaving = false
            return false
        }
    }

    func stopSaving() {
        guard isSaving else { return }
        // 同步等待队列落盘后关闭
        writeQueue.sync {
            flush()
            try? fileHandle?.close()
            fileHandle = nil
        }
        isSaving = false
    }

    func addData(_ data: SwData, timestamp: Date = Date()) {
        guard isSaving else { return }
        writeQueue.async { [weak self] in
            guard let self = self, self.isSaving else { return }
            let millis = Int64(timestamp.timeIntervalSince1970 * 1000)
            let values = data.values.map { String(describing: $0) }.joined(separator: ",")
            let line = "\(self.timestampFormatter.string(from: timestamp)),\(millis),\(values)\n"
            self.pendingLines.append(line)
            if self.pendingLines.count >= self.flushThreshold {
                self.flush()
            }
        }
    }

    private func flush() {
        guard !pendingLines.isEmpty, let fileHandle = fileHandle else { return }
        fileHandle.write(Data(pendingLines.joined().utf8))
        pendingLines.removeAll()
    }

    /// 已保存的 CSV 文件列表（按文件名倒序 = 最新在前）
    func savedFiles() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: dataDir,
                                                                  includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "csv" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// 清理旧文件，只保留最近 keep 个
    func clearOldFiles(keep: Int = 10) {
        let files = savedFiles()
        guard files.count > keep else { return }
        for file in files.dropFirst(keep) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
