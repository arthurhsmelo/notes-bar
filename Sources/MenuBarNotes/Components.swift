import SwiftUI

extension Color {
    static let hairline = Color.primary.opacity(0.09)
    static let softFill = Color.primary.opacity(0.05)
    static let focusBlue = Color(red: 0x3B / 255, green: 0x5B / 255, blue: 0xDB / 255)
}

struct IconButton: View {
    let systemName: String
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background(hovering ? Color.softFill : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .onHover { hovering = $0 }
    }
}

/// One note line: a dash that toggles done, and editable text.
struct NoteRow: View {
    @EnvironmentObject private var store: NotesStore
    let note: Note
    var showLocation = false
    @State private var draft: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.12)) {
                    if note.isArchived { store.restore(note.id) } else { store.toggleDone(note.id) }
                }
            } label: {
                Image(systemName: note.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(note.done ? Color.focusBlue : Color.secondary)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            .help(note.done ? "Mark not done" : "Mark done")
            .accessibilityLabel(note.done ? "Mark not done" : "Mark done")

            VStack(alignment: .leading, spacing: 2) {
                if note.done {
                    Text(note.text)
                        .strikethrough()
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField("", text: $draft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...8)
                        .focused($focused)
                        .onSubmit { commit(); focused = false }
                        .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
                        .onChange(of: draft) { _, value in
                            if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                store.setText(note.id, value)
                            }
                        }
                }
                if showLocation {
                    Text(locationLabel)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .draggable(note.id.uuidString) {
            Text(note.text)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.background, in: RoundedRectangle(cornerRadius: 6))
        }
        .contextMenu { menu }
        .onAppear { draft = note.text }
        .onChange(of: note.text) { _, value in if !focused { draft = value } }
    }

    private var locationLabel: String {
        if note.isArchived { return "Done list" }
        let folder = store.folderName(note.folderID)
        if let section = note.section { return "\(folder) / \(section.short)" }
        return folder
    }

    private func commit() {
        if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.delete(note.id)
        } else {
            store.setText(note.id, draft)
        }
    }

    @ViewBuilder private var menu: some View {
        if note.isArchived {
            Button("Restore") { store.restore(note.id) }
            Divider()
            Button("Delete", role: .destructive) { store.delete(note.id) }
        } else {
            activeMenu
        }
    }

    @ViewBuilder private var activeMenu: some View {
        Button(note.done ? "Mark not done" : "Mark done") { store.toggleDone(note.id) }
        if note.done {
            Button("Move to Done list") { store.archive(note.id) }
        }
        Menu("Move to") {
            ForEach(DaySection.allCases) { section in
                Button(section.title) { store.move(note.id, to: section) }
                    .disabled(note.folderID == store.daily.id && note.section == section)
            }
            if !store.activeFolders.isEmpty {
                Divider()
                ForEach(store.activeFolders) { folder in
                    Button(folder.name) { store.move(note.id, toFolder: folder.id) }
                        .disabled(note.folderID == folder.id)
                }
            }
        }
        Divider()
        Button("Delete", role: .destructive) { store.delete(note.id) }
    }
}

/// The soft "Write a note…" field.
struct AddNoteField: View {
    @EnvironmentObject private var store: NotesStore
    let folderID: UUID
    let section: DaySection?
    var placeholder = "Write a note…"
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit {
                    store.add(text, folderID: folderID, section: section)
                    text = ""
                    focused = true
                }
            if focused && !text.isEmpty {
                Text("⏎").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(Color.softFill, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}
