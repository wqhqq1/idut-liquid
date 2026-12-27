import SwiftUI
import WidgetKit

@main
struct IDUTWidgets: WidgetBundle {
    var body: some Widget {
        ScheduleWidget()
        CardWidgets().body
        SportsWidget()
        UtilityWidgets().body
        WaterCodeWidget()
        ClassLiveActivity()
        WaterCodeLiveActivity()
        WaterCodeControl()
    }
}

private struct CardWidgets: WidgetBundle {
    var body: some Widget {
        BalanceWidget()
        SpendingWidget()
        DashboardWidget()
    }
}

private struct UtilityWidgets: WidgetBundle {
    var body: some Widget {
        NetworkWidget()
        TrafficWidget()
        ElectricityWidget()
    }
}
