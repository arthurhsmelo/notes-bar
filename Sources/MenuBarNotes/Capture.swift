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

    func cycle(backwards: Bool = false) {
        guard !destinations.isEmpty else { return }
        index = (index + (backwards ? destinations.count - 1 : 1)) % destinations.count
    }
}

@MainActor
final class CaptureController: NSObject, NSWindowDelegate {
    static let shared = CaptureController()

    private var panel: CapturePanel?
    private var monitor: Any?
    private let model = CaptureModel()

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
        panel.contentView = NSHostingView(rootView: CaptureView(model: model, save: save, cancel: close))
        self.panel = panel

        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - 280, y: frame.minY + frame.height * 0.68))
        }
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
                default:
                    return event
                }
            }
        }
    }

    private func save() {
        if let dest = model.destination {
            NotesStore.shared.add(model.text, folderID: dest.folderID, section: dest.section)
        }
        close()
    }

    func close() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        panel?.orderOut(nil)
    }

    nonisolated func windowDidResignKey(_ notification: Notification) {
        Task { @MainActor in self.close() }
    }
}

struct CaptureView: View {
    @ObservedObject var model: CaptureModel
    let save: () -> Void
    let cancel: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "pencil")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
                TextField("Write a note…", text: $model.text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17))
                    .focused($focused)
                    .onSubmit(save)
            }
            .padding(.horizontal, 18)
            .frame(height: 72)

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
                .help("Change where the note goes (Tab)")
                Text("⇥ change").foregroundStyle(.secondary)
                Spacer()
                Text("esc cancel").foregroundStyle(.secondary)
                Text("⏎ save").fontWeight(.medium).padding(.leading, 8)
            }
            .font(.system(size: 11))
            .padding(.horizontal, 18)
            .frame(height: 59)
        }
        .frame(width: 560, height: 132)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.1)))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .onAppear { DispatchQueue.main.async { focused = true } }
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
