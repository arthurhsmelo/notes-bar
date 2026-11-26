import SwiftUI

/// Morning review: send each leftover note to a section (keys 1–4) or mark it done (⌫).
struct ReviewView: View {
    typealias Choice = NotesStore.ReviewChoice

    @EnvironmentObject private var store: NotesStore
    @Binding var screen: Screen
    @State private var items: [Note] = []
    @State private var choices: [UUID: Choice] = [:]
    @State private var focusIndex = 0
    @State private var monitor: Any?
    @State private var isCarryOver = false

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEEMMMd")
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(isCarryOver ? "Good morning" : "Reorganize")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Button(isCarryOver ? "Skip" : "Close") {
                        if isCarryOver { store.skipReview() }
                        screen = .main
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)

            HStack(spacing: 6) {
                ForEach(["1 Today", "2 Tomorrow", "3 Month", "4 Year", "⌫ Done"], id: \.self) { hint in
                    Text(hint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.softFill, in: RoundedRectangle(cornerRadius: 5))
                }
                Spacer(minLength: 0)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            if items.isEmpty {
                Spacer()
                Text("Nothing in Today or Tomorrow.")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, note in
                                row(note, index: index).id(note.id)
                            }
                        }
                        .padding(.horizontal, 8)
                    }
                    .onChange(of: focusIndex) { _, i in
                        if items.indices.contains(i) {
                            withAnimation { proxy.scrollTo(items[i].id, anchor: .center) }
                        }
                    }
                }
            }

            footer
        }
        .onAppear(perform: start)
        .onDisappear(perform: stop)
    }

    private var subtitle: String {
        guard isCarryOver else { return "Move notes between Today and Tomorrow." }
        let latest = items.map(\.movedAt).max() ?? Date()
        let day = Calendar.current.isDateInYesterday(latest) ? "yesterday" : Self.dayFormatter.string(from: latest)
        let noun = items.count == 1 ? "note" : "notes"
        return "\(items.count) \(noun) left from \(day). Where does each one go?"
    }

    // MARK: Rows

    @ViewBuilder private func row(_ note: Note, index: Int) -> some View {
        if index == focusIndex {
            VStack(alignment: .leading, spacing: 10) {
                Text(note.text).fontWeight(.medium)
                HStack(spacing: 6) {
                    ForEach(DaySection.allCases) { section in
                        choiceButton(section.short, .section(section))
                    }
                    choiceButton("Done", .done)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.softFill, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.focusBlue, lineWidth: 1.5))
        } else {
            Button { focusIndex = index } label: {
                HStack(spacing: 12) {
                    let choice = choices[note.id]
                    Text(note.text)
                        .strikethrough(choice == .done)
                        .foregroundStyle(choice == nil ? .primary : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(label(for: choice))
                        .font(.system(size: 11))
                        .foregroundStyle(choice == nil || choice == .done ? .secondary : .primary)
                }
                .padding(8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func choiceButton(_ title: String, _ choice: Choice) -> some View {
        let selected = choices[items[focusIndex].id] == choice
        return Button { assign(choice) } label: {
            Text(title)
                .font(.system(size: 12))
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(selected ? Color.primary : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .foregroundStyle(selected ? Color(nsColor: .windowBackgroundColor) : .primary)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.14)))
        }
        .buttonStyle(.plain)
    }

    private func label(for choice: Choice?) -> String {
        switch choice {
        case .section(let s): s.short
        case .done: "Done"
        case nil: "—"
        }
    }

    // MARK: Footer

    private var footer: some View {
        let sorted = items.filter { choices[$0.id] != nil }.count
        return HStack(spacing: 10) {
            if !items.isEmpty {
                ProgressView(value: Double(sorted), total: Double(items.count))
                    .progressViewStyle(.linear)
                    .tint(.primary)
                    .frame(width: 80)
                Text("\(sorted) of \(items.count)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: finish) {
                Text(isCarryOver ? "Start the day" : "Save")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Color.primary, in: RoundedRectangle(cornerRadius: 7))
                    .foregroundStyle(Color(nsColor: .windowBackgroundColor))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .overlay(alignment: .top) { Rectangle().fill(Color.hairline).frame(height: 1) }
    }

    // MARK: Logic

    private func start() {
        isCarryOver = store.needsReview
        items = store.reviewItems()
        choices = [:]
        for note in items where note.done { choices[note.id] = .done }
        focusIndex = items.firstIndex { choices[$0.id] == nil } ?? 0
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event) ? nil : event
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard !(event.window is CapturePanel), !items.isEmpty,
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        switch event.keyCode {
        case 51, 117: assign(.done); return true            // delete, forward delete
        case 125: focusIndex = min(focusIndex + 1, items.count - 1); return true  // down
        case 126: focusIndex = max(focusIndex - 1, 0); return true                // up
        default: break
        }
        switch event.charactersIgnoringModifiers {
        case "1": assign(.section(.today))
        case "2": assign(.section(.tomorrow))
        case "3": assign(.section(.month))
        case "4": assign(.section(.year))
        default: return false
        }
        return true
    }

    private func assign(_ choice: Choice) {
        guard items.indices.contains(focusIndex) else { return }
        choices[items[focusIndex].id] = choice
        let after = items.indices.dropFirst(focusIndex + 1).first { choices[items[$0].id] == nil }
        let before = items.indices.first { choices[items[$0].id] == nil }
        if let next = after ?? before { focusIndex = next }
    }

    private func finish() {
        if items.isEmpty {
            store.skipReview()
        } else {
            store.applyReview(items: items, choices: choices)
        }
        screen = .main
    }
}
