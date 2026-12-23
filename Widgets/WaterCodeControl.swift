import AppIntents
import SwiftUI
import WidgetKit

/// 控制中心、锁屏和操作按钮里的“用水码”。码在岛上时变成关闭。
struct WaterCodeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WidgetKind.waterControl, provider: Provider()) { isShown in
            ControlWidgetButton(action: ToggleWaterCodeIntent()) {
                Label(isShown ? "关闭用水码" : "用水码", systemImage: isShown ? "xmark" : "shower.fill")
            }
        }
        .displayName("洗浴用水码")
        .description("读取今天的用水码并放到灵动岛，再点一下收掉。")
    }

    struct Provider: ControlValueProvider {
        var previewValue: Bool { false }

        func currentValue() async throws -> Bool { SharedStore().load()?.showsWater(at: .now) ?? false }
    }
}
