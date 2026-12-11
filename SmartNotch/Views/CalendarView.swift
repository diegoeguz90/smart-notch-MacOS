import AppKit
import EventKit
import SwiftUI

struct CalendarView: View {
    @ObservedObject var calendar: CalendarManager

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    var body: some View {
        Group {
            if !calendar.hasAccess {
                permissionView
            } else if let event = calendar.nextEvent {
                eventCard(event)
            } else {
                emptyEventsView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var permissionView: some View {
        VStack(spacing: 8) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 24))
                .foregroundStyle(.white.opacity(0.6))
            Text("Acceso al Calendario requerido")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            Button("Conceder permiso") {
                if calendar.authorizationStatus == .denied || calendar.authorizationStatus == .restricted {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                        NSWorkspace.shared.open(url)
                    }
                } else {
                    calendar.requestAccess()
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
    }

    private func eventCard(_ event: UpcomingEventInfo) -> some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.accentColor)
                .frame(width: 4, height: 68)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(calendar.relativeTimeText(for: event))
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.accentColor.opacity(0.25)))
                        .foregroundStyle(Color.accentColor)

                    Spacer()

                    Text("\(Self.timeFormatter.string(from: event.startDate)) – \(Self.timeFormatter.string(from: event.endDate))")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }

                Text(event.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                HStack {
                    if let location = event.location, !location.isEmpty {
                        Label(location, systemImage: "mappin.and.ellipse")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                    Spacer()
                    if let url = event.meetingURL {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            Label("Unirse", systemImage: "video.fill")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
        )
    }

    private var emptyEventsView: some View {
        VStack(spacing: 6) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 24))
                .foregroundStyle(.green.opacity(0.8))
            Text("Agenda libre por hoy")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
            Text("No hay más reuniones programadas")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
        }
    }
}
