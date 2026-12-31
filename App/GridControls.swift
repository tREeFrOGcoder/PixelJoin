import SwiftUI

/// The editor and the defaults screen use the same grid options.
struct GridControls: View {
    @Binding var options: Options
    var count: Int?

    private enum Mode: String, CaseIterable { case fill = "等格铺满", fit = "整图留边", original = "原尺寸" }
    private var mode: Binding<Mode> {
        Binding(get: {
            if options.sizing == .original { return .original }
            return options.gridWhole == true ? .fit : .fill
        }, set: { next in
            options.sizing = next == .original ? .original : .aligned
            options.gridWhole = next == .fit
        })
    }

    var body: some View {
        Picker("网格取景", selection: mode) {
            ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented)
        HStack(spacing: 8) {
            let auto = options.autoColumns == true
            let columns = options.gridColumns(count: count ?? 30)
            Text(count == nil && auto ? "按张数选列" : "网格 \(columns) 列").monospacedDigit()
            Button {
                if auto { options.columns = count == nil ? 2 : columns }
                options.autoColumns = !auto
            } label: {
                Label("自动", systemImage: auto ? "checkmark.circle.fill" : "circle")
                    .font(.subheadline.weight(.medium)).fixedSize().frame(minHeight: 38)
            }.buttonStyle(.borderless).accessibilityIdentifier("gridColumnsAuto")
                .accessibilityValue(auto ? "开启" : "关闭")
            Spacer()
            Stepper("网格列数",value: Binding(get: { columns }, set: { value in
                options.autoColumns = false
                options.columns = value
            }), in: 1...max(1,min(8,count ?? 8)))
                .labelsHidden().disabled(count == 1 || (auto && count == nil))
        }
    }
}
