import CheeseWizCore
import SwiftUI

/// A date of a log, changed with the system's picker. Below it a date still to come says
/// that it is.
struct LogDate: View {
    let label: LocalizedStringResource
    @Binding var day: Day
    @Environment(\.timeZone) private var timeZone
    #if os(iOS)
        /// From the middle of a line of body text to its baseline.
        @ScaledMetric(relativeTo: .body) private var baselineBelowMiddle = 6
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            DatePicker(selection: noon, displayedComponents: .date) { Text(label) }
                .labelsHidden()
                #if os(iOS)
                    .datePickerStyle(.compact)
                    // The system's picker gives its top edge as the baseline of its text.
                    .alignmentGuide(.firstTextBaseline) { [baselineBelowMiddle] picker in
                        picker[VerticalAlignment.center] + baselineBelowMiddle
                    }
                #else
                    // Without the arrows of the other styles. Each press on one changes the
                    // date, which can move the entry, and the next press of a pointer left
                    // where it was would then change the date of another.
                    .datePickerStyle(.field)
                #endif
            EachDay { today in
                if day > today {
                    Text(.logDateToCome).quietText().accessibilityIdentifier("date-to-come")
                }
            }
        }
    }

    /// The picker's calendar marks today, and does so for the reader only in the reader's
    /// own time zone, so it is given the day as a moment there.
    private var noon: Binding<Date> {
        Binding { day.noon(in: timeZone) } set: { day = Day(of: $0, in: timeZone) }
    }
}

/// Shows what depends on the day it is, and shows it again when a new day begins: a page
/// can stay open overnight.
struct EachDay<Content: View>: View {
    @ViewBuilder let content: (_ today: Day) -> Content
    @Environment(\.calendar) private var calendar

    var body: some View {
        TimelineView(.explicit(days)) { content(Day(of: $0.date, in: calendar.timeZone)) }
    }

    /// Now, and then the start of each day to come.
    private var days: some Sequence<Date> {
        sequence(first: .now) { [calendar] in calendar.dateInterval(of: .day, for: $0)?.end }
    }
}
