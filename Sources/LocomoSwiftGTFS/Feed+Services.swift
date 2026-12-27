//
//  Feed+Services.swift
//  LocomoSwift
//

import Foundation

extension Feed {
    /// The services that run on a day.
    ///
    /// Combines the weekly patterns of ``serviceCalendars`` with the exceptions
    /// of ``calendarDates``. A trip runs if its ``Trip/serviceID`` is included:
    ///
    /// ```swift
    /// let services = feed.activeServices(on: ServiceDate(.now, in: agency.timeZone))
    /// let trips = feed.trips?.filter { services.contains($0.serviceID) }
    /// ```
    ///
    /// Trips past midnight belong to the service of the day before: at 1 AM,
    /// look at both days.
    ///
    /// This reads both collections. Keep the result rather than calling it for
    /// each trip.
    public func activeServices(on day: ServiceDate) -> Set<LSID> {
        var services = Set<LSID>()
        for calendar in serviceCalendars?.calendars ?? [] where calendar.isActive(on: day) {
            services.insert(calendar.serviceID)
        }
        for exception in calendarDates?.dates ?? [] where exception.date == day {
            switch exception.exceptionType {
            case .added: services.insert(exception.serviceID)
            case .removed: services.remove(exception.serviceID)
            }
        }
        return services
    }
}
