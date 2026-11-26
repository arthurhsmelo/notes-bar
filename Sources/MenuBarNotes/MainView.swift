import SwiftUI

enum Screen { case main, review, folders, done }

struct RootView: View {
    @EnvironmentObject private var store: NotesStore
    @State private var screen: Screen = .main

    var body: some View {
        Group {
            switch screen {
            case .main: MainView(screen: $screen)
            case .review: ReviewView(screen: $screen)
            case .folders: FoldersView(screen: $screen)
            case .done: DoneView(screen: $screen)
            }
        }
        .frame(width: 400, height: 580)
        .font(.system(size: 13))
        .onAppear(perform: openReviewIfDue)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            if !(note.object is CapturePanel) { openReviewIfDue() }
        }
    }

    private func openReviewIfDue() {
        if screen == .main && store.needsReview { screen = .review }
    }
}

struct MainView: View {
    @EnvironmentObject private var store: NotesStore
    @Binding var screen: Screen
    @State private var expanded: Set<DaySection> = [.today]
    @State private var searching = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEEMMMMd")
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            header
            if searching {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search all notes", text: $query)
                        .textFieldStyle(.plain)
                        .focused($searchFocused)
                        .onExitCommand { closeSearch() }
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Color.softFill, in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            } else if store.currentFolder.isDaily {
                Text(Self.dateFormatter.string(from: Date()))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !query.isEmpty {
                        searchResults
                    } else if store.currentFolder.isDaily {
                        dailySections
                    } else {
                        folderNotes
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }

            footer
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Menu {
                Button(store.daily.name) { store.currentFolderID = store.daily.id }
                if !store.activeFolders.isEmpty {
                    Divider()
                    ForEach(store.activeFolders) { folder in
                        Button(folder.name) { store.currentFolderID = folder.id }
                    }
                }
                Divider()
                Button("Manage folders…") { screen = .folders }
            } label: {
                HStack(spacing: 5) {
                    Text(store.currentFolder.name).font(.system(size: 13, weight: .semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Switch folder")

            Spacer()

            IconButton(systemName: "sun.max", help: "Morning review") { screen = .review }
            IconButton(systemName: "checkmark.circle", help: "Done list") { screen = .done }
            IconButton(systemName: "magnifyingglass", help: "Search") {
                if searching { closeSearch() } else { searching = true; searchFocused = true }
            }
            Menu {
                Button("Morning review") { screen = .review }
                Button("Quick note  ⌥⌘N") { CaptureController.shared.show() }
                Button("Done list") { screen = .done }
                Button("Folders…") { screen = .folders }
                Divider()
                Button("Open data folder") { NSWorkspace.shared.open(store.dataDirectory) }
                Button("Quit Notes") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More")
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private func closeSearch() {
        searching = false
        query = ""
    }

    // MARK: Content

    @ViewBuilder private var dailySections: some View {
        SectionBlock(section: .today, expanded: $expanded)
        Rectangle().fill(Color.hairline).frame(height: 1).padding(.vertical, 12)
        ForEach([DaySection.tomorrow, .month, .year]) { section in
            SectionBlock(section: section, expanded: $expanded)
        }
    }

    @ViewBuilder private var folderNotes: some View {
        let notes = store.notes(in: store.currentFolderID)
        ForEach(notes) { NoteRow(note: $0) }
        AddNoteField(folderID: store.currentFolderID, section: nil)
            .padding(.top, notes.isEmpty ? 0 : 6)
    }

    @ViewBuilder private var searchResults: some View {
        let results = store.search(query)
        if results.isEmpty {
            Text("No notes match “\(query)”")
                .foregroundStyle(.secondary)
                .padding(.vertical, 8)
        }
        ForEach(results) { NoteRow(note: $0, showLocation: true) }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Text(store.currentFolder.isDaily ? "Drag a note onto a section to move it" : "\(store.count(in: store.currentFolderID)) notes")
            Spacer()
            Button("⌥⌘N quick note") { CaptureController.shared.show() }
                .buttonStyle(.plain)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .frame(height: 34)
        .overlay(alignment: .top) { Rectangle().fill(Color.hairline).frame(height: 1) }
    }
}

/// A Daily section: a header that folds, its notes, and a drop target.
struct SectionBlock: View {
    @EnvironmentObject private var store: NotesStore
    let section: DaySection
    @Binding var expanded: Set<DaySection>
    @State private var targeted = false

    private var isOpen: Bool { expanded.contains(section) }

    var body: some View {
        let notes = store.notes(in: store.daily.id, section: section)
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.15)) {
                    if isOpen { expanded.remove(section) } else { expanded.insert(section) }
                }
            } label: {
                HStack {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isOpen ? .primary : .secondary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .frame(width: 12)
                    Text(section.title)
                        .font(.system(size: 13, weight: section == .today ? .semibold : .medium))
                    Spacer()
                    Text("\(notes.count)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(height: 34)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(notes) { NoteRow(note: $0) }
                    AddNoteField(folderID: store.daily.id, section: section)
                        .padding(.top, notes.isEmpty ? 0 : 6)
                        .padding(.bottom, 4)
                }
                .padding(.leading, 18)
            }
        }
        .padding(.horizontal, 6)
        .background(targeted ? Color.focusBlue.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Color.focusBlue, lineWidth: 1.5)
            }
        }
        .padding(.horizontal, -6)
        .dropDestination(for: String.self) { items, _ in
            let ids = items.compactMap(UUID.init(uuidString:))
            ids.forEach { store.move($0, to: section) }
            return !ids.isEmpty
        } isTargeted: { targeted = $0 }
    }
}
