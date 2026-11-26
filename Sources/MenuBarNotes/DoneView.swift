import SwiftUI

/// Everything checked off, grouped by the day it was finished.
struct DoneView: View {
    @EnvironmentObject private var store: NotesStore
    @Binding var screen: Screen
    @State private var confirmClear = false

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEEMMMd")
        return f
    }()

    private struct Day: Identifiable {
        let id: Date
        let title: String
        let notes: [Note]
    }

    private var days: [Day] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: store.archivedNotes) { calendar.startOfDay(for: $0.finishedAt) }
        return grouped.keys.sorted(by: >).map { day in
            let title = calendar.isDateInToday(day) ? "Today"
                : calendar.isDateInYesterday(day) ? "Yesterday"
                : Self.dayFormatter.string(from: day)
            return Day(id: day, title: title, notes: grouped[day]!)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                IconButton(systemName: "chevron.left", help: "Back") { screen = .main }
                Text("Done").font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 8)

            if store.archivedNotes.isEmpty {
                Spacer()
                VStack(spacing: 6) {
                    Text("Nothing here yet")
                    Text("Checked-off notes move here during the morning review.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 32)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(days) { day in
                            Text(day.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.top, day.id == days.first?.id ? 4 : 18)
                                .padding(.bottom, 4)
                            ForEach(day.notes) { DoneRow(note: $0) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }

            HStack {
                Text("\(store.archivedNotes.count) done")
                Spacer()
                if !store.archivedNotes.isEmpty {
                    Button("Clear list…") { confirmClear = true }
                        .buttonStyle(.plain)
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .frame(height: 34)
            .overlay(alignment: .top) { Rectangle().fill(Color.hairline).frame(height: 1) }
        }
        .confirmationDialog("Clear the Done list?", isPresented: $confirmClear) {
            Button("Delete \(store.archivedNotes.count) notes", role: .destructive) { store.clearDoneList() }
        } message: {
            Text("These notes will be deleted. This can’t be undone.")
        }
    }
}

private struct DoneRow: View {
    @EnvironmentObject private var store: NotesStore
    let note: Note
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button { store.restore(note.id) } label: {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.focusBlue)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            .help("Restore: uncheck and put it back")
            .accessibilityLabel("Restore")

            VStack(alignment: .leading, spacing: 2) {
                Text(note.text)
                    .strikethrough()
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(location)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 5)
        .contextMenu {
            Button("Restore") { store.restore(note.id) }
            Divider()
            Button("Delete", role: .destructive) { store.delete(note.id) }
        }
    }

    private var location: String {
        let folder = store.folderName(note.folderID)
        guard !folder.isEmpty else { return "Deleted folder" }
        if let section = note.section { return "\(folder) / \(section.short)" }
        return folder
    }
}
