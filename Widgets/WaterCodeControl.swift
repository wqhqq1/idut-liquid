import AppIntents
import SwiftUI
import WidgetKit

/// 控制中心、锁屏和操作按钮里的“用水码”。
struct WaterCodeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WidgetKind.waterControl) {
            ControlWidgetButton(action: ShowWaterCodeIntent()) {
                Label("用水码", systemImage: "shower.fill")
            }
        }
        .displayName("洗浴用水码")
        .description("读取今天的用水码并放到灵动岛。")
    }
}
