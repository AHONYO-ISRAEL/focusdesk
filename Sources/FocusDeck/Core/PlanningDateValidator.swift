import Foundation

enum PlanningValidationError: LocalizedError, Equatable {
    case pastDate
    case pastStartTime
    case pastEndTime
    case invalidRange

    var errorDescription: String? {
        switch self {
        case .pastDate:
            "You cannot plan activities for a date that has already passed."
        case .pastStartTime:
            "This start date and time has already passed. Choose a future time."
        case .pastEndTime:
            "The end date and time must be in the future."
        case .invalidRange:
            "The end date and time must be after the start date and time."
        }
    }
}

/// Central timezone-aware validator enforcing future-only creation/scheduling rules
/// while preserving historical records for viewing and editing.
enum PlanningDateValidator {
    static var calendar: Calendar { Calendar.current }
    static var currentTimeZoneAbbreviation: String {
        TimeZone.current.abbreviation() ?? TimeZone.current.identifier
    }

    static let currentDayGuidance = "You can still plan for today, provided the selected time has not passed."

    /// Minimum selectable date (start of today in the current local timezone).
    static func startOfToday(relativeTo now: Date = .now) -> Date {
        calendar.startOfDay(for: now)
    }

    /// True if the entire calendar day has already passed.
    static func isPastDay(_ date: Date, relativeTo now: Date = .now) -> Bool {
        calendar.startOfDay(for: date) < startOfToday(relativeTo: now)
    }

    /// True if a calendar month has completely ended.
    static func isPastMonth(_ key: MonthKey, relativeTo now: Date = .now) -> Bool {
        key.hasEnded(relativeTo: now, calendar: calendar)
    }

    /// Validates an all-day item or objective target date (date only, no time check).
    static func validateDateOnly(_ date: Date, relativeTo now: Date = .now) -> PlanningValidationError? {
        isPastDay(date, relativeTo: now) ? .pastDate : nil
    }

    /// Validates a timed scheduled item (both start and end required, in the future, end > start).
    static func validateTimedRange(
        start: Date,
        end: Date,
        relativeTo now: Date = .now
    ) -> PlanningValidationError? {
        if start < now { return .pastStartTime }
        if end < now { return .pastEndTime }
        if end <= start { return .invalidRange }
        return nil
    }

    /// Combines a calendar day from `day` with hour/minute components from `time`.
    static func combining(day: Date, time: Date) -> Date {
        let dayComps = calendar.dateComponents([.year, .month, .day], from: day)
        let timeComps = calendar.dateComponents([.hour, .minute], from: time)
        var merged = DateComponents()
        merged.year = dayComps.year
        merged.month = dayComps.month
        merged.day = dayComps.day
        merged.hour = timeComps.hour
        merged.minute = timeComps.minute
        return calendar.date(from: merged) ?? day
    }

    static func localizedDateTime(_ date: Date, includeTimeZone: Bool = true) -> String {
        let base = date.formatted(date: .abbreviated, time: .shortened)
        return includeTimeZone ? "\(base) (\(currentTimeZoneAbbreviation))" : base
    }
}
