import SwiftUI

struct FoldersView: View {
    @EnvironmentObject private var store: NotesStore
    @Binding var screen: Screen
    @State private var creating = false
    @State private var newName = ""
    @State private var renamingID: UUID?
    @State private var renameText = ""
    @State private var pendingDelete: Folder?
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                IconButton(systemName: "chevron.left", help: "Back") { screen = .main }
                Text("Folders").font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    row(store.daily, subtitle: "Today · Tomorrow · Month · Year", icon: "calendar")

                    sectionLabel("ACTIVE")
                    ForEach(store.activeFolders) { folder in
                        row(folder, subtitle: subtitle(folder), icon: "folder")
                    }
                    if creating {
                        HStack(spacing: 10) {
                            Image(systemName: "folder").foregroundStyle(.secondary).frame(width: 18)
                            TextField("Folder name, e.g. Dev cycle · Q1", text: $newName)
                                .textFieldStyle(.plain)
                                .focused($fieldFocused)
                                .onSubmit {
                                    if let folder = store.createFolder(newName) { store.currentFolderID = folder.id }
                                    newName = ""
                                    creating = false
                                }
                                .onExitCommand { creating = false; newName = "" }
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 40)
                        .background(Color.softFill, in: RoundedRectangle(cornerRadius: 8))
                    } else {
                        Button {
                            creating = true
                            fieldFocused = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus").frame(width: 18)
                                Text("New folder")
                                Spacer()
                            }
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .frame(height: 40)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    if !store.archivedFolders.isEmpty {
                        sectionLabel("ARCHIVED")
                        ForEach(store.archivedFolders) { folder in
                            row(folder, subtitle: nil, icon: "archivebox")
                        }
                    }
                }
                .padding(.horizontal, 8)
            }

            Text("Folders are plain notes, no sections. Archive when the cycle ends.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .frame(height: 34)
                .overlay(alignment: .top) { Rectangle().fill(Color.hairline).frame(height: 1) }
        }
        .confirmationDialog(
            "Delete “\(pendingDelete?.name ?? "")”?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
        ) {
            Button("Delete folder and its notes", role: .destructive) {
                if let folder = pendingDelete { store.deleteFolder(folder.id) }
                pendingDelete = nil
            }
        } message: {
            Text("Its \(pendingDelete.map { store.count(in: $0.id) } ?? 0) notes will be deleted. This can’t be undone.")
        }
    }

    private func subtitle(_ folder: Folder) -> String {
        let count = store.count(in: folder.id)
        let edited = RelativeDateTimeFormatter().localizedString(for: folder.updatedAt, relativeTo: Date())
        return "\(count) \(count == 1 ? "note" : "notes") · edited \(edited)"
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .tracking(0.3)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 18)
            .padding(.bottom, 6)
    }

    @ViewBuilder private func row(_ folder: Folder, subtitle: String?, icon: String) -> some View {
        let selected = folder.id == store.currentFolderID
        if renamingID == folder.id {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(.secondary).frame(width: 18)
                TextField("Name", text: $renameText)
                    .textFieldStyle(.plain)
                    .focused($fieldFocused)
                    .onSubmit { store.rename(folder.id, to: renameText); renamingID = nil }
                    .onExitCommand { renamingID = nil }
            }
            .padding(.horizontal, 8)
            .frame(height: 44)
            .background(Color.softFill, in: RoundedRectangle(cornerRadius: 8))
        } else {
            Button {
                if folder.archived { store.setArchived(folder.id, false) }
                store.currentFolderID = folder.id
                screen = .main
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .foregroundStyle(selected ? .primary : .secondary)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(folder.name)
                            .fontWeight(folder.archived ? .regular : .medium)
                            .foregroundStyle(folder.archived ? .secondary : .primary)
                        if let subtitle {
                            Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if folder.archived {
                        Text("\(store.count(in: folder.id))").font(.system(size: 11)).foregroundStyle(.secondary)
                    } else if selected {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: subtitle == nil ? 38 : 46)
                .background(selected ? Color.softFill : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                if !folder.isDaily {
                    Button("Rename") {
                        renameText = folder.name
                        renamingID = folder.id
                        fieldFocused = true
                    }
                    Button(folder.archived ? "Unarchive" : "Archive") { store.setArchived(folder.id, !folder.archived) }
                    Divider()
                    Button("Delete…", role: .destructive) { pendingDelete = folder }
                }
            }
        }
    }
}
