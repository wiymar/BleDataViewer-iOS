import SwiftUI

/// 扫描页：列出扫描到的设备，点击连接
struct ScanView: View {
    @EnvironmentObject var viewModel: BleViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showAll = false

    var body: some View {
        NavigationStack {
            List(viewModel.bleManager.scanResults) { device in
                Button {
                    viewModel.bleManager.connect(device)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(device.name ?? "未知设备")
                            .foregroundColor(.primary)
                        HStack {
                            Text(device.id.uuidString.prefix(8).uppercased())
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(device.rssi) dBm")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .overlay {
                if viewModel.bleManager.scanResults.isEmpty {
                    VStack(spacing: 8) {
                        ProgressView()
                        Text("正在扫描...")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("选择设备")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(showAll ? "只看目标设备" : "显示全部") {
                        showAll.toggle()
                        viewModel.bleManager.setShowAllDevices(showAll)
                        viewModel.bleManager.restartScan()
                    }
                }
            }
            .onAppear {
                viewModel.bleManager.setShowAllDevices(showAll)
                viewModel.bleManager.startScan()
            }
            .onDisappear {
                viewModel.bleManager.stopScan()
            }
        }
    }
}
