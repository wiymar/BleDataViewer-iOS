import SwiftUI

/// 数据页：实时显示 10 路通道当前值（6 位小数）
struct DataView: View {
    @EnvironmentObject var viewModel: BleViewModel

    var body: some View {
        NavigationStack {
            List {
                if let data = viewModel.bleManager.receivedData {
                    ForEach(Array(SwData.channelNames.enumerated()), id: \.offset) { index, name in
                        HStack {
                            Circle()
                                .fill(viewModel.channelColors[safe: index] ?? SwData.defaultColors[index])
                                .frame(width: 10, height: 10)
                            Text(name)
                                .foregroundColor(viewModel.channelColors[safe: index] ?? SwData.defaultColors[index])
                            Spacer()
                            Text(String(format: "%.6f", data.values[index]))
                                .font(.system(.body, design: .monospaced))
                        }
                    }
                } else {
                    Text("尚未收到数据")
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("数据")
        }
    }
}
