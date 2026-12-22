import SwiftUI
import WidgetKit

@main
struct IDUTWidgets: WidgetBundle {
    var body: some Widget {
        ScheduleWidget()
        BalanceWidget()
        WaterCodeWidget()
        WaterCodeLiveActivity()
        WaterCodeControl()
    }
}
