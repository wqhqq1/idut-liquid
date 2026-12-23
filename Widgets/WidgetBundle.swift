import SwiftUI
import WidgetKit

@main
struct IDUTWidgets: WidgetBundle {
    var body: some Widget {
        ScheduleWidget()
        BalanceWidget()
        SportsWidget()
        NetworkWidget()
        WaterCodeWidget()
        ClassLiveActivity()
        ClassEndLiveActivity()
        WaterCodeLiveActivity()
        WaterCodeControl()
    }
}
