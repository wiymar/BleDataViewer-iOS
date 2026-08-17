import SwiftUI

/// 通道页：选择显示哪些波形通道（点击行切换开关）
struct ChannelsView: View {
    @EnvironmentObject var viewModel: BleViewModel

    var body: some View {
        NavigationStack {
            List {
                Section(header: Text("选择要显示的波形通道")) {
                    ForEach(Array(SwData.channelNames.enumerated()), id: \.offset) { index, name in
                        Button {
                            viewModel.toggleChannel(index)
                        } label: {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(viewModel.channelColors[safe: index] ?? SwData.defaultColors[index])
                                    .frame(width: 16, height: 16)
                                Text(name)
                                Spacer()
                                if viewModel.selectedChannels.contains(index) {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.accentColor)
                                }
                            }
                        }
                        .foregroundColor(.primary)
                    }
                }
                Section {
                    Button("清空波形数据") {
                        viewModel.clearWaveform()
                    }
                }
            }
            .navigationTitle("通道")
        }
    }
}
