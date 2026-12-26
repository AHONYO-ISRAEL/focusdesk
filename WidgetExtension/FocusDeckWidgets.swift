import WidgetKit
import SwiftUI

@main
struct FocusDeckWidgetBundle: WidgetBundle {
    var body: some Widget {
        DailyPulseWidget()
        TodayFocusWidget()
        WeeklyOverviewWidget()
    }
}
