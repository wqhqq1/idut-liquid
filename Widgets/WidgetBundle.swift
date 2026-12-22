import SwiftUI
import WidgetKit

@main
struct IDUTWidgets: WidgetBundle {
    var body: some Widget {
        ScheduleWidget()
        BalanceWidget()
        WaterCodeLiveActivity()
        WaterCodeControl()
    }
}
