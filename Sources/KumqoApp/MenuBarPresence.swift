import AppKit
import Combine

/// Kumqo lives in the status bar, and macOS gives such an app no menu bar of its own.
/// While one of its ordinary windows is open it becomes a regular app, with its menus and a
/// Dock icon; Float, the wheel and notices never change that.
@MainActor final class MenuBarPresence {
    private var observations=Set<AnyCancellable>()
    private var claim:Task<Void,Never>?
    static var hasOpenWindow:Bool { NSApp.windows.contains{$0.isMiniaturized || ($0.isVisible && $0.canBecomeMain)} }
    init() {
        // Occlusion also reports windows that are ordered out without closing.
        for name in [NSWindow.didBecomeKeyNotification,NSWindow.didBecomeMainNotification,NSWindow.willCloseNotification,NSWindow.didMiniaturizeNotification,NSWindow.didChangeOcclusionStateNotification,NSApplication.didUnhideNotification] {
            NotificationCenter.default.publisher(for:name).sink { [weak self] _ in DispatchQueue.main.async { self?.update() } }.store(in:&observations)
        }
    }
    func update() {
        // Hiding the app hides its windows too, but they are still open.
        guard !NSApp.isHidden else { return }
        let policy:NSApplication.ActivationPolicy=Self.hasOpenWindow ? .regular:.accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        claim?.cancel();claim=policy == .regular ? Task { await Self.claimMenuBar() }:nil
    }
    static var ownsMenuBar:Bool { NSWorkspace.shared.menuBarOwningApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier }
    /// Waits up to a second, because macOS reports activation changes late.
    private static func reached(_ condition:()->Bool,tries:Int=20)async->Bool {
        for _ in 0..<tries {
            if condition() { return true }
            do { try await Task.sleep(nanoseconds:50_000_000) } catch { return false }
        }
        return condition()
    }
    /// The menu bar only changes hands on a fresh activation, so an app that was already active
    /// steps back for a moment and returns to the same window. Gives up when the user is in another app.
    private static func claimMenuBar()async {
        for attempt in 0..<4 {
            guard await reached({NSApp.isActive}),!Task.isCancelled else { return }
            if await reached({ownsMenuBar},tries:attempt == 0 ? 4:20) { return }
            guard !Task.isCancelled,NSApp.isActive else { return }
            let key=NSApp.keyWindow
            NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.dock").first?.activate(options:[])
            _=await reached({!NSApp.isActive})
            guard !Task.isCancelled else { return }
            NSApp.activate(ignoringOtherApps:true)
            if let key,key.isVisible { key.makeKeyAndOrderFront(nil) }
        }
    }
}

/// Own-window check of who owns the menu bar. Reads the system state; needs no permission.
@MainActor final class MenuBarSmoke:NSObject,NSApplicationDelegate {
    private var presence:MenuBarPresence?
    private var failures:[String]=[]
    private func check(_ valid:Bool,_ name:String) { print((valid ? "PASS ":"FAIL ")+name+" [policy \(NSApp.activationPolicy().rawValue), active \(NSApp.isActive), menu bar \(NSWorkspace.shared.menuBarOwningApplication?.localizedName ?? "none")]");if !valid { failures.append(name) } }
    private func pause()async { try? await Task.sleep(nanoseconds:1_500_000_000) }
    private var ownsMenuBar:Bool { MenuBarPresence.ownsMenuBar }
    private func window()->NSWindow {
        let result=NSWindow(contentRect:NSRect(x:200,y:200,width:320,height:180),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        result.title="Kumqo Menu Bar Test";result.isReleasedWhenClosed=false;return result
    }
    private func open(_ window:NSWindow) { window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true) }
    func applicationDidFinishLaunching(_ notification:Notification) {
        presence=MenuBarPresence()
        Task {
            let float=FloatShelfController(urls:[]);float.showWindow(nil);await pause()
            check(NSApp.activationPolicy() == .accessory && !ownsMenuBar,"Float alone leaves the menu bar to the other app")
            let first=window(),second=window()
            open(first);await pause();check(NSApp.activationPolicy() == .regular && ownsMenuBar && first.isKeyWindow,"An open window brings Kumqo's menus and keeps the keyboard")
            open(second);await pause();first.close();await pause();check(ownsMenuBar,"Closing one of two windows keeps them")
            second.orderOut(nil);await pause();check(NSApp.activationPolicy() == .accessory,"Without windows Kumqo leaves the Dock")
            check(float.window?.isVisible == true,"Float stays on screen")
            open(first);await pause();check(NSApp.activationPolicy() == .regular && ownsMenuBar,"Opening a window again brings the menus back")
            exit(failures.isEmpty ? 0:1)
        }
    }
}
