import Foundation
import SwiftUI

enum DaySection: String, Codable, CaseIterable, Identifiable {
    case today, tomorrow, month, year

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .tomorrow: "Tomorrow"
        case .month: "Later this month"
        case .year: "Later this year"
        }
    }

    var short: String {
        switch self {
        case .today: "Today"
        case .tomorrow: "Tomorrow"
        case .month: "Month"
        case .year: "Year"
        }
    }
}

struct Note: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    var done = false
    var folderID: UUID
    /// Only used in the Daily folder.
    var section: DaySection?
    var createdAt = Date()
    /// When the note last landed in its current section. Drives the morning review.
    var movedAt = Date()
    /// When it was checked off.
    var completedAt: Date?
    /// When it went to the Done list. Notes there are hidden from sections and folders.
    var archivedAt: Date?

    var isArchived: Bool { archivedAt != nil }
    var finishedAt: Date { completedAt ?? archivedAt ?? movedAt }
}

struct Folder: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var isDaily = false
    var archived = false
    var createdAt = Date()
    var updatedAt = Date()
}

private struct StoreData: Codable {
    var folders: [Folder]
    var notes: [Note]
    var currentFolderID: UUID?
    var lastReviewDay: Date?
}

/// Where a new note goes: a Daily section, or a plain folder.
struct Destination: Equatable, Identifiable {
    var folderID: UUID
    var section: DaySection?
    var folderName: String
    var id: String { folderID.uuidString + (section?.rawValue ?? "") }
}

@MainActor
final class NotesStore: ObservableObject {
    static let shared = NotesStore()

    @Published private(set) var folders: [Folder] = []
    @Published private(set) var notes: [Note] = []
    @Published private(set) var lastReviewDay: Date?
    @Published var currentFolderID: UUID {
        didSet { save() }
    }

    private let fileURL: URL
    var dataDirectory: URL { fileURL.deletingLastPathComponent() }

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MenuBarNotes", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("notes.json")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: fileURL),
           let stored = try? decoder.decode(StoreData.self, from: data),
           stored.folders.contains(where: { $0.isDaily }) {
            folders = stored.folders
            notes = stored.notes
            lastReviewDay = stored.lastReviewDay
            currentFolderID = stored.currentFolderID ?? stored.folders.first(where: { $0.isDaily })!.id
        } else {
            let daily = Folder(name: "Daily", isDaily: true)
            folders = [daily]
            currentFolderID = daily.id
            save()
        }
        if !folders.contains(where: { $0.id == currentFolderID }) { currentFolderID = daily.id }
    }

    // MARK: Queries

    var daily: Folder { folders.first { $0.isDaily }! }
    var currentFolder: Folder { folders.first { $0.id == currentFolderID } ?? daily }
    var activeFolders: [Folder] { folders.filter { !$0.isDaily && !$0.archived } }
    var archivedFolders: [Folder] { folders.filter { !$0.isDaily && $0.archived } }

    func notes(in folderID: UUID, section: DaySection? = nil) -> [Note] {
        notes.filter { !$0.isArchived && $0.folderID == folderID && (section == nil || $0.section == section) }
    }

    func count(in folderID: UUID) -> Int { notes(in: folderID).count }

    /// The Done list, most recently finished first.
    var archivedNotes: [Note] {
        notes.filter(\.isArchived).sorted { $0.finishedAt > $1.finishedAt }
    }

    func note(_ id: UUID) -> Note? { notes.first { $0.id == id } }

    func folderName(_ id: UUID) -> String { folders.first { $0.id == id }?.name ?? "" }

    func search(_ query: String) -> [Note] {
        notes.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    var captureDestinations: [Destination] {
        DaySection.allCases.map { Destination(folderID: daily.id, section: $0, folderName: daily.name) }
            + activeFolders.map { Destination(folderID: $0.id, section: nil, folderName: $0.name) }
    }

    // MARK: Morning review

    /// Today/Tomorrow notes in Daily that landed there before today.
    var staleNotes: [Note] {
        let start = Calendar.current.startOfDay(for: Date())
        return notes.filter {
            !$0.isArchived && $0.folderID == daily.id
                && ($0.section == .today || $0.section == .tomorrow) && $0.movedAt < start
        }
    }

    var reviewedToday: Bool { lastReviewDay.map { Calendar.current.isDateInToday($0) } ?? false }
    var needsReview: Bool { !reviewedToday && !staleNotes.isEmpty }

    /// Stale notes when a review is due, otherwise everything in Today and Tomorrow.
    func reviewItems() -> [Note] {
        if needsReview { return staleNotes }
        return notes(in: daily.id, section: .today) + notes(in: daily.id, section: .tomorrow)
    }

    enum ReviewChoice: Equatable {
        case section(DaySection)
        case done
    }

    func applyReview(items: [Note], choices: [UUID: ReviewChoice]) {
        for item in items {
            switch choices[item.id] {
            case .done:
                archiveInPlace(item.id)
            case .section(let s):
                moveInPlace(item.id, folderID: daily.id, section: s)
            case nil:
                moveInPlace(item.id, folderID: daily.id, section: .today)
            }
        }
        // Notes checked off before today anywhere else (Month, Year, folders) go to the Done list too.
        let start = Calendar.current.startOfDay(for: Date())
        for note in notes where note.done && !note.isArchived && note.finishedAt < start {
            archiveInPlace(note.id)
        }
        lastReviewDay = Date()
        save()
    }

    // MARK: Done list

    func archive(_ id: UUID) {
        archiveInPlace(id)
        save()
    }

    /// Takes a note off the Done list and puts it back where it was, unchecked.
    func restore(_ id: UUID) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        let note = notes[i]
        let folderExists = folders.contains { $0.id == note.folderID }
        notes[i].done = false
        notes[i].completedAt = nil
        notes[i].archivedAt = nil
        if folderExists && (note.folderID != daily.id || note.section != nil) {
            moveInPlace(id, folderID: note.folderID, section: note.section)
        } else {
            moveInPlace(id, folderID: daily.id, section: .today)
        }
        save()
    }

    func clearDoneList() {
        notes.removeAll(where: \.isArchived)
        save()
    }

    private func archiveInPlace(_ id: UUID) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[i].done = true
        if notes[i].completedAt == nil { notes[i].completedAt = Date() }
        notes[i].archivedAt = Date()
    }

    func skipReview() {
        lastReviewDay = Date()
        save()
    }

    // MARK: Note edits

    @discardableResult
    func add(_ text: String, folderID: UUID, section: DaySection?) -> Note? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let isDaily = folderID == daily.id
        let note = Note(text: trimmed, folderID: folderID, section: isDaily ? (section ?? .today) : nil)
        notes.append(note)
        touchFolder(folderID)
        save()
        return note
    }

    func setText(_ id: UUID, _ text: String) {
        guard let i = notes.firstIndex(where: { $0.id == id }), notes[i].text != text else { return }
        notes[i].text = text
        touchFolder(notes[i].folderID)
        save()
    }

    func toggleDone(_ id: UUID) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[i].done.toggle()
        notes[i].completedAt = notes[i].done ? Date() : nil
        save()
    }

    func delete(_ id: UUID) {
        notes.removeAll { $0.id == id }
        save()
    }

    func move(_ id: UUID, to section: DaySection) {
        moveInPlace(id, folderID: daily.id, section: section)
        save()
    }

    func move(_ id: UUID, toFolder folderID: UUID) {
        moveInPlace(id, folderID: folderID, section: folderID == daily.id ? .today : nil)
        save()
    }

    /// Moves a note to the end of its new place.
    private func moveInPlace(_ id: UUID, folderID: UUID, section: DaySection?) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        var note = notes.remove(at: i)
        note.folderID = folderID
        note.section = section
        note.movedAt = Date()
        notes.append(note)
        touchFolder(folderID)
    }

    // MARK: Folders

    @discardableResult
    func createFolder(_ name: String) -> Folder? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let folder = Folder(name: trimmed)
        folders.append(folder)
        save()
        return folder
    }

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = folders.firstIndex(where: { $0.id == id }) else { return }
        folders[i].name = trimmed
        save()
    }

    func setArchived(_ id: UUID, _ archived: Bool) {
        guard let i = folders.firstIndex(where: { $0.id == id }), !folders[i].isDaily else { return }
        folders[i].archived = archived
        if archived && currentFolderID == id { currentFolderID = daily.id }
        save()
    }

    func deleteFolder(_ id: UUID) {
        guard let folder = folders.first(where: { $0.id == id }), !folder.isDaily else { return }
        folders.removeAll { $0.id == id }
        notes.removeAll { $0.folderID == id }
        if currentFolderID == id { currentFolderID = daily.id }
        save()
    }

    private func touchFolder(_ id: UUID) {
        if let i = folders.firstIndex(where: { $0.id == id }) { folders[i].updatedAt = Date() }
    }

    // MARK: Persistence

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = StoreData(folders: folders, notes: notes, currentFolderID: currentFolderID, lastReviewDay: lastReviewDay)
        if let encoded = try? encoder.encode(data) {
            try? encoded.write(to: fileURL, options: .atomic)
        }
    }
}
