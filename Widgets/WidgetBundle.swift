import SwiftUI
import WidgetKit

@main
struct IDUTWidgets: WidgetBundle {
    var body: some Widget {
        ScheduleWidget()
        BalanceWidget()
        SportsWidget()
        WaterCodeWidget()
        WaterCodeLiveActivity()
        WaterCodeControl()
    }
}
