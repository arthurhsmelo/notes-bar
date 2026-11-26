import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A borderless floating panel that can take keyboard focus without activating the app.
final class CapturePanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 560, height: 132),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }
}

@MainActor
final class CaptureModel: ObservableObject {
    @Published var text = ""
    @Published var destinations: [Destination] = []
    @Published var index = 0

    var destination: Destination? { destinations.indices.contains(index) ? destinations[index] : nil }

    /// Each non-empty line becomes its own note.
    var lines: [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    func cycle(backwards: Bool = false) {
        guard !destinations.isEmpty else { return }
        index = (index + (backwards ? destinations.count - 1 : 1)) % destinations.count
    }
}

@MainActor
final class CaptureController: NSObject, NSWindowDelegate {
    static let shared = CaptureController()

    private static let width: CGFloat = 560
    private static let positionKey = "capturePanelTopLeft"

    private var panel: CapturePanel?
    private var monitor: Any?
    private let model = CaptureModel()
    /// Top-left corner of the panel, so it grows downward as lines are added.
    private var topLeft: NSPoint?

    func toggle() {
        if panel?.isVisible == true { close() } else { show() }
    }

    func show() {
        let store = NotesStore.shared
        model.text = ""
        model.destinations = store.captureDestinations
        model.index = 0

        let panel = self.panel ?? CapturePanel()
        panel.delegate = self
        let hosting = NSHostingView(rootView: CaptureView(
            model: model, save: save, cancel: close,
            heightChanged: { [weak self] height in self?.resize(to: height) }
        ))
        hosting.sizingOptions = []  // the controller sizes the panel, keeping its top edge fixed
        panel.contentView = hosting
        self.panel = panel

        topLeft = savedTopLeft() ?? defaultTopLeft()
        resize(to: panel.frame.height)
        panel.makeKeyAndOrderFront(nil)

        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, event.window === self.panel else { return event }
                switch Int(event.keyCode) {
                case kVK_Tab:
                    self.model.cycle(backwards: event.modifierFlags.contains(.shift))
                    return nil
                case kVK_Escape:
                    self.close()
                    return nil
                case kVK_Return, kVK_ANSI_KeypadEnter:
                    if event.modifierFlags.contains(.shift) {
                        // New line inside the field: one more note.
                        NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil)
                    } else {
                        self.save()
                    }
                    return nil
                default:
                    return event
                }
            }
        }
    }

    private func save() {
        if let dest = model.destination {
            for line in model.lines {
                NotesStore.shared.add(line, folderID: dest.folderID, section: dest.section)
            }
        }
        close()
    }

    func close() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        panel?.orderOut(nil)
    }

    // MARK: Size and position

    private func resize(to height: CGFloat) {
        guard let panel, let topLeft, height > 0 else { return }
        panel.setFrame(NSRect(x: topLeft.x, y: topLeft.y - height, width: Self.width, height: height), display: true)
    }

    private func defaultTopLeft() -> NSPoint {
        let frame = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        return NSPoint(x: frame.midX - Self.width / 2, y: frame.minY + frame.height * 0.78)
    }

    /// The last place the user dragged the panel to, if it is still on a connected screen.
    private func savedTopLeft() -> NSPoint? {
        guard let stored = UserDefaults.standard.string(forKey: Self.positionKey) else { return nil }
        let point = NSPointFromString(stored)
        let probe = NSPoint(x: point.x + 40, y: point.y - 40)
        return NSScreen.screens.contains { $0.visibleFrame.contains(probe) } ? point : nil
    }

    nonisolated func windowDidMove(_ notification: Notification) {
        Task { @MainActor in
            guard let panel = self.panel, panel.isVisible else { return }
            let point = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
            self.topLeft = point
            UserDefaults.standard.set(NSStringFromPoint(point), forKey: Self.positionKey)
        }
    }

    nonisolated func windowDidResignKey(_ notification: Notification) {
        Task { @MainActor in self.close() }
    }
}

struct CaptureView: View {
    @ObservedObject var model: CaptureModel
    let save: () -> Void
    let cancel: () -> Void
    let heightChanged: (CGFloat) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: "pencil")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
                TextField("Write a note…", text: $model.text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17))
                    .lineLimit(1...12)
                    .focused($focused)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 24)
            .frame(minHeight: 72)

            Rectangle().fill(Color.hairline).frame(height: 1)

            HStack(spacing: 6) {
                Button { model.cycle() } label: {
                    HStack(spacing: 6) {
                        Text(model.destination?.folderName ?? "")
                        if let section = model.destination?.section {
                            Text("/").foregroundStyle(.secondary)
                            Text(section.short).fontWeight(.semibold)
                        }
                    }
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Color.softFill, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .help("Change where the notes go (Tab)")
                Text("⇥ change").foregroundStyle(.secondary)
                Spacer()
                Text("⇧⏎ another note").foregroundStyle(.secondary)
                Text("esc").foregroundStyle(.secondary).padding(.leading, 8)
                Text(saveLabel).fontWeight(.medium).padding(.leading, 8)
            }
            .font(.system(size: 11))
            .padding(.horizontal, 18)
            .frame(height: 59)
        }
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.1)))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { heightChanged(proxy.size.height) }
                .onChange(of: proxy.size.height) { _, h in heightChanged(h) }
        })
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    private var saveLabel: String {
        let count = model.lines.count
        return count > 1 ? "⏎ save \(count) notes" : "⏎ save"
    }
}

/// System-wide hotkey through Carbon; needs no Accessibility permission.
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue().action()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        let id = EventHotKeyID(signature: OSType(0x4D424E54), id: 1) // "MBNT"
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &ref)
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
