import SwiftUI

struct Options: Codable {
    var strips = [Strip(enabled:true,action:.brightness),Strip(enabled:true,action:.volume),
                  Strip(enabled:false,action:.seek),Strip(enabled:false,action:.keyboard)]
    var independent = true
    var smart = true
    var tickStep = 1
    var cooldown = EdgeGesture.typingDelay
    var interval = 0.34
    var glow = false
    var thickness = 5.0
    var glowTime = 0.8
    var compact = false
    var glass = true
    var edit = true
    var colors = [String:Int]()
    var useColors = true
    var adapt = false
    var pauseMouse = false
    var exceptions = [String:String]()
    var useExceptions = false
    var player = Player.automatic
    var seekSeconds = 60.0
    var dimLevel = 0.02
    var lock = true
    var showTouch = true

    static func load() -> Options {
        let d = UserDefaults.standard
        if let data = d.data(forKey:"options11"), let o = try? JSONDecoder().decode(Self.self,from:data),
           o.strips.count == 4 { return o }
        var o = Options()
        for (i,key) in ["left","right"].enumerated() {
            if let action = Control(rawValue:d.string(forKey:key) ?? "") {
                o.strips[i].action = action
                o.strips[i].enabled = action != .off
            }
            if d.double(forKey:key+"Width") > 0 { o.strips[i].width = d.double(forKey:key+"Width") }
        }
        for i in o.strips.indices { o.strips[i].speed = d.double(forKey:"speed") > 0 ? d.double(forKey:"speed") : 1.0 }
        return o
    }
    func color(_ action: Control) -> Color {
        let defaults: [Control:Int] = [.brightness:0xff9f0a,.volume:0x218aff,.seek:0xb26bfa,.keyboard:0x12b49d,.player:0xf15386]
        let n = (useColors ? colors[action.rawValue] : nil) ?? defaults[action] ?? 0x888888
        return Color(red:Double(n >> 16)/255,green:Double((n >> 8)&255)/255,blue:Double(n&255)/255)
    }
    mutating func setColor(_ value: Color, for action: Control) {
        guard let c = NSColor(value).usingColorSpace(.sRGB) else { return }
        colors[action.rawValue] = Int(c.redComponent*255)*65536 + Int(c.greenComponent*255)*256 + Int(c.blueComponent*255)
    }
}

final class Glow {
    private var panel: NSPanel?
    private var bar = CALayer()
    private var track = CALayer()
    private var dismiss: DispatchWorkItem?
    func hide() {
        dismiss?.cancel()
        panel?.orderOut(nil)
    }
    func show(_ side: Side, value: Double, color: Color, options: Options) {
        guard options.glow, let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let frame = screen.frame
        let horizontal = side.horizontal
        let size = horizontal ? frame.width : frame.height
        let width = options.thickness
        let rect = NSRect(x:side == .right ? frame.maxX-36 : frame.minX,
                          y:side == .top ? frame.maxY-36 : frame.minY,
                          width:horizontal ? size : 36,height:horizontal ? 36 : size)
        if panel == nil {
            let win = NSPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            win.ignoresMouseEvents = true
            win.isOpaque = false
            win.backgroundColor = .clear
            win.hasShadow = false
            win.hidesOnDeactivate = false
            win.level = .statusBar
            win.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle,.stationary]
            win.contentView?.wantsLayer = true
            win.contentView?.layer?.addSublayer(track)
            win.contentView?.layer?.addSublayer(bar)
            panel = win
        }
        if panel?.frame != rect { panel?.setFrame(rect,display:true) }
        let offset = (side == .right || side == .top) ? 34-width : 2
        let length = max(0,min(1,value))*size
        let tint = NSColor(color)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        track.frame = horizontal ? CGRect(x:0,y:offset,width:size,height:width) : CGRect(x:offset,y:0,width:width,height:size)
        bar.frame = horizontal ? CGRect(x:0,y:offset,width:length,height:width) : CGRect(x:offset,y:0,width:width,height:length)
        bar.cornerRadius = width/2
        bar.backgroundColor = tint.cgColor
        track.backgroundColor = tint.withAlphaComponent(0.13).cgColor
        bar.shadowColor = tint.cgColor
        bar.shadowOffset = .zero
        bar.shadowOpacity = 0.95
        bar.shadowRadius = width*1.6
        CATransaction.commit()
        panel?.alphaValue = 1
        if panel?.isVisible != true { panel?.orderFrontRegardless() }
        dismiss?.cancel()
        let job = DispatchWorkItem { [weak self] in self?.panel?.orderOut(nil) }
        dismiss = job
        DispatchQueue.main.asyncAfter(deadline:.now()+options.glowTime,execute:job)
    }
}
