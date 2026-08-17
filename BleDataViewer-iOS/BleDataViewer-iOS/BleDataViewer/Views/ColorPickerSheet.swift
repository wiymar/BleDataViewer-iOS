import SwiftUI

/// 颜色选择器：14 色预设色板网格（每行 5 个），点击即选中并生效
struct ColorPickerSheet: View {
    let channelName: String
    let currentColor: Color
    let onSelect: (Color) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Color

    init(channelName: String, currentColor: Color, onSelect: @escaping (Color) -> Void) {
        self.channelName = channelName
        self.currentColor = currentColor
        self.onSelect = onSelect
        _selected = State(initialValue: currentColor)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                // 当前颜色预览
                HStack(spacing: 8) {
                    Circle()
                        .fill(selected)
                        .frame(width: 24, height: 24)
                    Text("当前颜色")
                        .font(.body)
                }

                // 预设色板网格：每行 5 个
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 5),
                          spacing: 16) {
                    ForEach(Array(SwData.presetColors.enumerated()), id: \.offset) { _, color in
                        Circle()
                            .fill(color)
                            .frame(width: 40, height: 40)
                            .overlay(
                                Circle().stroke(
                                    color == selected ? Color.accentColor : Color.gray.opacity(0.3),
                                    lineWidth: color == selected ? 3 : 1
                                )
                            )
                            .onTapGesture {
                                selected = color
                                onSelect(color)
                            }
                    }
                }
                .padding(.vertical, 8)

                Spacer()
            }
            .padding()
            .navigationTitle("选择 \(channelName) 的颜色")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
