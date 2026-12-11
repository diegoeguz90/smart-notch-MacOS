import AppKit
import EventKit
import Foundation

struct UpcomingEventInfo: Equatable, Sendable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let calendarColorHex: String?
    let location: String?
    let meetingURL: URL?
    let isAllDay: Bool
}

/// Gestiona la lectura del próximo evento del calendario usando `EventKit`.
@MainActor
final class CalendarManager: ObservableObject {
    @Published var authorizationStatus: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
    @Published var nextEvent: UpcomingEventInfo? = nil
    @Published var now: Date = Date()

    private let eventStore = EKEventStore()
    private var refreshTimer: Timer?
    private var storeObserver: NSObjectProtocol?

    init() {
        checkAuthorizationAndFetch()
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: eventStore,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.fetchNextEvent()
            }
        }

        refreshTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.now = Date()
                self?.fetchNextEvent()
            }
        }
    }

    deinit {
        if let storeObserver {
            NotificationCenter.default.removeObserver(storeObserver)
        }
        refreshTimer?.invalidate()
    }

    var hasAccess: Bool {
        authorizationStatus == .fullAccess || authorizationStatus == .authorized
    }

    func requestAccess() {
        Task {
            do {
                let granted = try await eventStore.requestFullAccessToEvents()
                authorizationStatus = EKEventStore.authorizationStatus(for: .event)
                if granted {
                    fetchNextEvent()
                }
            } catch {
                authorizationStatus = EKEventStore.authorizationStatus(for: .event)
            }
        }
    }

    func checkAuthorizationAndFetch() {
        authorizationStatus = EKEventStore.authorizationStatus(for: .event)
        if hasAccess {
            fetchNextEvent()
        }
    }

    func fetchNextEvent() {
        guard hasAccess else { return }

        let current = Date()
        self.now = current
        let endOfDay = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: current) ?? current.addingTimeInterval(86400)

        let predicate = eventStore.predicateForEvents(withStart: current.addingTimeInterval(-3600), end: endOfDay, calendars: nil)
        let events = eventStore.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > current }
            .sorted { $0.startDate < $1.startDate }

        if let first = events.first {
            let meetingURL = extractMeetingURL(from: first)
            nextEvent = UpcomingEventInfo(
                id: first.eventIdentifier ?? UUID().uuidString,
                title: first.title ?? "Sin título",
                startDate: first.startDate,
                endDate: first.endDate,
                calendarColorHex: nil,
                location: first.location,
                meetingURL: meetingURL,
                isAllDay: first.isAllDay
            )
        } else {
            nextEvent = nil
        }
    }

    func relativeTimeText(for event: UpcomingEventInfo) -> String {
        let diff = event.startDate.timeIntervalSince(now)
        if diff <= 0 {
            return "En curso"
        }
        let minutes = Int(ceil(diff / 60.0))
        if minutes < 60 {
            return "En \(minutes) min"
        }
        let hours = minutes / 60
        let rem = minutes % 60
        return rem > 0 ? "En \(hours) h \(rem) min" : "En \(hours) h"
    }

    private func extractMeetingURL(from event: EKEvent) -> URL? {
        if let url = event.url { return url }
        let candidates = [event.location, event.notes].compactMap { $0 }
        for text in candidates {
            if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
                let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
                if let url = matches.first?.url {
                    return url
                }
            }
        }
        return nil
    }
}
