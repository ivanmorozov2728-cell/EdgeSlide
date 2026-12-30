import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let model = Model.shared
    let bar = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    var window: NSWindow!
    var timer: Timer?
    private var lastTitle = ""
    private lazy var soundObserver = SoundObserver { [weak self] in self?.model.refreshSound() }
    let pause = NSMenuItem(title:"",action:#selector(toggle),keyEquivalent:"")
    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle:"Настройки EdgeSlide…",action:#selector(show),keyEquivalent:",").target = self
        pause.target = self
        menu.addItem(pause)
        menu.addItem(withTitle:"Переподключить трекпад",action:#selector(reconnect),keyEquivalent:"").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle:"Завершить EdgeSlide",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        bar.menu = menu
        model.updateBar = { [weak self] in self?.render() }
        model.refreshAccess()
        window = NSWindow(contentViewController:NSHostingController(rootView:SettingsView(model:model)))
        window.styleMask = [.titled,.closable,.miniaturizable,.fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "EdgeSlide"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        reconnect()
        // Brightness still needs a fallback for external changes.
        timer = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
            guard let self else { return }
            self.model.refreshLight()
            if self.soundObserver.needsPolling { self.model.refreshSound() }
            if !self.model.cursorReady && self.model.visible { self.model.refreshAccess() }
        }
        timer?.tolerance = 0.4
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(reconnect),name:NSWorkspace.didWakeNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(unlock),name:NSWorkspace.willSleepNotification,object:nil)
        if NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword:keyAEPropData)?.enumCodeValue != keyAELaunchedAsLogInItem { show() }
    }
    func render() {
        guard let button = bar.button else { return }
        let key = "\(model.label(.brightness))|\(model.label(.volume))|\(model.sound == 0)|\(model.enabled && model.connected)"
        guard lastTitle != key else { return }
        lastTitle = key
        let text = NSMutableAttributedString()
        for item in [Control.brightness, Control.volume] {
            let symbol = item == .volume && model.sound == 0 ? "speaker.slash.fill" : item.icon
            if let icon = NSImage(systemSymbolName:symbol,accessibilityDescription:item.rawValue) {
                let attachment = NSTextAttachment()
                attachment.image = icon
                attachment.bounds = NSRect(x:0,y:-3,width:18,height:16)
                text.append(NSAttributedString(attachment:attachment))
            }
            text.append(NSAttributedString(string:" "+model.label(item)+(item == .brightness ? "   " : ""),attributes:[.font:NSFont.monospacedDigitSystemFont(ofSize:12,weight:.medium),.foregroundColor:NSColor.labelColor]))
        }
        button.attributedTitle = text
        button.alphaValue = model.enabled && model.connected ? 1 : 0.55
        button.toolTip = "EdgeSlide — настройки жестов"
    }
    func menuWillOpen(_ menu:NSMenu) { pause.title = model.enabled ? "Приостановить жесты" : "Включить жесты" }
    @objc func unlock() { CursorLock.shared.release() }
    @objc func toggle() { CursorLock.shared.release(); model.enabled.toggle(); render() }
    @objc func reconnect() { soundObserver.start(); model.connect() }
    func applicationDidBecomeActive(_ notification: Notification) { model.refresh() }
    func windowDidChangeOcclusionState(_ notification: Notification) {
        model.visible = window.occlusionState.contains(.visible)
    }
    @objc func show() {
        model.visible = true
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func windowWillClose(_ notification:Notification) { model.visible = false }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool { show(); return true }
    func applicationWillTerminate(_ notification:Notification) { timer?.invalidate(); soundObserver.stop(); CursorLock.shared.release(); stopPad() }
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.run()
