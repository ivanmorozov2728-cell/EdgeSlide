import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let model = Model.shared
    let bar = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    private var window: NSWindow?
    var timer: Timer?
    private var lastTitle = ""
    private lazy var soundObserver = SoundObserver { [weak self] in self?.model.refreshSound() }
    let pause = NSMenuItem(title:"",action:#selector(toggle),keyEquivalent:"")
    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle:"Настройки EdgeSlide…",action:#selector(show),keyEquivalent:",").target = self
        menu.addItem(withTitle:"Снимок экрана",action:#selector(shot),keyEquivalent:"").target = self
        menu.addItem(withTitle:"Пауза медиа",action:#selector(pauseMedia),keyEquivalent:"").target = self
        menu.addItem(withTitle:"Пуск / пауза",action:#selector(toggleMedia),keyEquivalent:"").target = self
        menu.addItem(.separator())
        pause.target = self
        menu.addItem(pause)
        menu.addItem(withTitle:"Переподключить трекпад",action:#selector(reconnect),keyEquivalent:"").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle:"Завершить EdgeSlide",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        bar.menu = menu
        model.updateBar = { [weak self] in self?.render() }
        soundObserver.routeChanged = { [weak self] in self?.model.outputChanged() }
        model.monitor()
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(changedApp),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        installMenu()
        model.pollingChanged = { [weak self] in self?.updatePolling() }
        model.mixer.activityChanged = model.pollingChanged
        reconnect()
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(reconnect),name:NSWorkspace.didWakeNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(unlock),name:NSWorkspace.willSleepNotification,object:nil)
        if NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword:keyAEPropData)?.enumCodeValue != keyAELaunchedAsLogInItem { show() }
    }
    private func installMenu() {
        let main = NSMenu()
        let appMenu = NSMenu(title:"EdgeSlide")
        main.addItem(withTitle:"EdgeSlide",action:nil,keyEquivalent:"").submenu = appMenu
        appMenu.addItem(withTitle:"Об EdgeSlide",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"Настройки…",action:#selector(show),keyEquivalent:",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"Скрыть EdgeSlide",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        appMenu.addItem(withTitle:"Завершить EdgeSlide",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let windows = NSMenu(title:"Окно")
        main.addItem(withTitle:"Окно",action:nil,keyEquivalent:"").submenu = windows
        windows.addItem(withTitle:"Свернуть",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        windows.addItem(withTitle:"Закрыть",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        NSApp.windowsMenu = windows
        NSApp.mainMenu = main
    }

    private func updatePolling() {
        let needed = model.visible || !model.options.compact || model.mixer.active
        guard needed != (timer != nil) else { return }
        guard needed else { timer?.invalidate(); timer = nil; return }
        timer = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
            guard let self else { return }
            if self.model.mixer.active { self.model.mixer.check() }
            if self.model.visible || !self.model.options.compact {
                self.model.refreshLight()
                if self.soundObserver.needsPolling { self.model.refreshSound() }
            }
            if self.model.visible && !self.model.cursorReady { self.model.refreshAccess() }
        }
        timer?.tolerance = 0.4
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController:NSHostingController(rootView:SettingsView(model:model)))
        window.styleMask = [.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView]
        window.contentMinSize = NSSize(width:855,height:574)
        window.setContentSize(NSSize(width:920,height:706))
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.titleVisibility = .hidden
        window.title = "EdgeSlide"
        window.isReleasedWhenClosed = false
        window.delegate = self
        if !window.setFrameUsingName("EdgeSlideSettingsV2") { window.center() }
        window.setFrameAutosaveName("EdgeSlideSettingsV2")
        return window
    }

    func render() {
        guard let button = bar.button else { return }
        if model.options.compact && model.barFeedback == nil && lastTitle == "compact" + String(model.running) { return }
        var items: [(String,String)] = [(Control.brightness.icon,model.label(.brightness)),
            (model.sound == 0 ? "speaker.slash.fill" : Control.volume.icon,model.label(.volume))]
        if let feedback = model.barFeedback { items = [feedback] }
        else if model.options.compact { items = [(model.running ? "slider.horizontal.3" : "pause.circle","")] }
        let key = model.options.compact && model.barFeedback == nil ? "compact" + String(model.running) : items.map { $0.0 + $0.1 }.joined() + String(model.running)
        guard lastTitle != key else { return }
        lastTitle = key
        let text = NSMutableAttributedString()
        for (index,item) in items.enumerated() {
            if index > 0 { text.append(NSAttributedString(string:"   ")) }
            if let icon = NSImage(systemSymbolName:item.0,accessibilityDescription:item.1) {
                let attachment = NSTextAttachment()
                attachment.image = icon
                attachment.bounds = NSRect(x:0,y:-3,width:18,height:16)
                text.append(NSAttributedString(attachment:attachment))
            }
            if !item.1.isEmpty {
                text.append(NSAttributedString(string:" "+item.1,attributes:[.font:NSFont.monospacedDigitSystemFont(ofSize:12,weight:.medium),.foregroundColor:NSColor.labelColor]))
            }
        }
        button.attributedTitle = text
        button.alphaValue = model.running ? 1 : 0.55
        button.toolTip = "EdgeSlide — настройки жестов"
    }
    func menuWillOpen(_ menu:NSMenu) { pause.title = model.enabled ? "Приостановить жесты" : "Включить жесты" }
    @objc func shot() { model.screenshot() }
    @objc func pauseMedia() { model.playback(.pause) }
    @objc func toggleMedia() { model.playback(.play) }
    @objc func changedApp(_ note: Notification) { model.contextChanged() }
    @objc func unlock() { model.cancelStroke(); model.mixer.stop() }
    @objc func toggle() { model.setEnabled(!model.enabled) }
    @objc func reconnect() { soundObserver.start(); model.connect(); updatePolling() }
    func applicationDidBecomeActive(_ notification: Notification) { model.refresh() }
    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window, notification.object as? NSWindow === window else { return }
        model.visible = window.occlusionState.contains(.visible)
        if !model.visible && model.calibration != nil { model.calibrate(nil) }
    }
    @objc func show() {
        let settings = window ?? makeWindow()
        window = settings
        if settings.isMiniaturized { settings.deminiaturize(nil) }
        if !model.visible { model.refresh() }
        model.visible = true
        settings.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func windowWillClose(_ notification:Notification) {
        model.visible = false
        model.padVisible = false
        if model.calibration != nil { model.calibrate(nil) }
        window?.delegate = nil
        window = nil
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool { show(); return true }
    func applicationWillTerminate(_ notification:Notification) { timer?.invalidate(); model.stopCapture(); model.mixer.stop(); soundObserver.stop(); CursorLock.shared.release(); stopPad() }
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.run()
