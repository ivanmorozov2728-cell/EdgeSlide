import Foundation

var gesture = EdgeGesture()
func move(_ x: Double, _ y: Double, count: Int = 1, id: Int = 1, width: Double = 0.1) -> Double? {
    if gesture.phase == .idle && count == 1 {
        let start = gesture.move(count,id,x,y,width:width,time:0)
        _ = gesture.move(count,id,x,y,width:width,time:0.03)
        return start
    }
    return gesture.move(count,id,x,y,width:width,time:0.10)
}
func lift() {
    precondition(move(0,0,count:0) == nil)
    precondition(gesture.phase == .idle)
}

precondition(move(0.06,0.2) == nil)
precondition(move(0.06,0.22) == nil)
precondition(move(0.06,0.28)! > 0 && gesture.left)
precondition(abs(move(0.06,0.48)! - 0.2) < 0.0001)
precondition(move(0.06,0.3)! < 0)
precondition(move(0.16,0.35) == nil)
precondition(move(0.06,0.5) == nil)
lift()

precondition(move(0.96,0.8) == nil)
precondition(move(0.96,0.7)! < 0 && !gesture.left)
precondition(move(0.95,0.5,count:2) == nil)
precondition(move(0.95,0.3) == nil)
lift()

precondition(move(0.5,0.5) == nil)
precondition(move(0.02,0.7) == nil)
lift()
precondition(move(0.04,0.5) == nil)
precondition(move(0.09,0.51) == nil)
precondition(move(0.09,0.8) == nil)
lift()
precondition(move(0.15,0.3) == nil)
precondition(move(0.15,0.5) == nil)
lift()
precondition(move(0.15,0.3,width:0.18) == nil)
precondition(move(0.15,0.5,width:0.18)! > 0)
precondition(move(0.15,0.65,id:2,width:0.18) == nil)
lift()
print("Gesture tests passed")

func locked(_ left: Control = .brightness, _ right: Control = .volume) -> Bool {
    gesture.locksCursor(leftAction:left, rightAction:right)
}
precondition(!locked())
_ = move(0.03,0.2)
precondition(locked() && !locked(.off))
_ = move(0.03,0.4)
precondition(locked())
lift()
precondition(!locked())
_ = move(0.96,0.4)
precondition(locked() && !locked(.brightness,.off))
_ = move(0.96,0.3)
precondition(locked())
_ = move(0.96,0.3,count:2)
precondition(!locked())
lift()
_ = move(0.5,0.3)
precondition(!locked())
lift()
_ = move(0.05,0.2)
_ = move(0.09,0.2)
precondition(!locked())
lift()
print("Cursor lock tests passed")

var ticks = LevelTicks()
precondition(!ticks.changed(0.5))
precondition(!ticks.changed(0.504))
precondition(ticks.changed(0.51))
precondition(ticks.changed(0.52))
precondition(ticks.changed(0.51))
precondition(ticks.changed(1.0))
precondition(!ticks.changed(1.0))
precondition(ticks.changed(0))
precondition(!ticks.changed(0))
print("Haptic step tests passed")

func sample(_ time: Double, _ y: Double, x: Double = 0.05, key: Double = .infinity,
            broad: Bool = false, fingers: Int = 1) -> Double? {
    gesture.move(fingers,1,x,y,width:0.1,time:time,broad:broad,sinceKey:key)
}
for delay in [0.0,0.12,0.30,0.649] {
    precondition(sample(0,0.3,key:delay) == nil && !locked())
    precondition(sample(0.6,0.4) == nil && sample(0.7,0.6) == nil)
    lift()
}
for x in [0.04,0.96] {
    precondition(sample(0,0.3,x:x,key:0.66) == nil && locked())
    precondition(sample(0.03,0.38,x:x) == nil)
    precondition(sample(0.08,0.4,x:x)! > 0)
    precondition(sample(0.1,0.5,x:x,key:0.01) == nil && !locked())
    precondition(sample(1,0.7,x:x) == nil)
    lift()
}
precondition(sample(0,0.3,broad:true) == nil && !locked())
precondition(sample(0.1,0.4) == nil && sample(0.2,0.6) == nil)
lift()
_ = sample(0,0.4)
_ = sample(0.04,0.42)
precondition(sample(0.09,0.5,broad:true) == nil && !locked())
lift()
_ = sample(0,0.4)
_ = sample(0.04,0.42)
precondition(sample(0.09,0.5,fingers:2) == nil && !locked())
lift()
_ = sample(0,0.4)
_ = sample(0.1,0.41)
precondition(sample(1,0.52) == nil && !locked())
lift()
_ = sample(0,0.4)
_ = sample(0.04,0.43,x:0.075)
precondition(sample(0.1,0.54) == nil && !locked())
lift()
print("Typing, palm, resting contact and diagonal rejection tests passed")

// Test both sides, both vertical directions and both lateral directions.
for x in [0.05, 0.95] {
    for dy in [-1.0, 1.0] {
        for dx in [-1.0, 1.0] {
            for slope in [0.20, 0.25, 0.3, 0.5, 1.0] {
                for step in 0...24 {
                    let distance = Double(step)*0.005
                    precondition(sample(Double(step)*0.01,0.5+dy*distance,
                                        x:x+dx*slope*distance) == nil)
                }
                precondition(!locked())
                lift()
            }
            _ = sample(0,0.5,x:x)
            _ = sample(0.04,0.5+dy*0.04,x:x+dx*0.002)
            precondition(sample(0.1,0.5+dy*0.09,x:x)! * dy > 0)
            precondition(sample(0.12,0.5+dy*0.11,x:x+dx*0.010) == nil && locked())
            precondition(sample(0.13,0.5+dy*0.12,x:x+dx*0.019) == nil && !locked())
            precondition(sample(0.18,0.5+dy*0.2,x:x) == nil)
            lift()
        }
    }
}
print("Diagonal and turn rejection tests passed")

// Quick strokes retain travel above the dead zone. Short taps stay inert.
_ = sample(0,0.4)
_ = sample(0.015,0.455,x:0.056)
precondition(abs(sample(0.045,0.54,x:0.059)! - 0.10) < 0.0001)
lift()
_ = sample(0,0.4)
_ = sample(0.025,0.43)
precondition(sample(0.12,0.449) == nil)
lift()
_ = sample(0,0.4)
_ = sample(0.2,0.42,x:0.056)
precondition(sample(0.75,0.46,x:0.058)! > 0)
precondition(sample(0.76,0.48,x:0.068) == nil && locked())
precondition(sample(0.77,0.49,x:0.059)! > 0)
precondition(sample(0.8,0.44,x:0.058)! < 0)
lift()
for x in [0.05,0.95] {
    for sign in [-1.0,1.0] {
        for slope in [0.0,0.07,0.12] {
            for length in [0.065,0.12,0.24] {
                for frames in [5,14,45,75] {
                    var travel = 0.0
                    for i in 0...frames {
                        let d = length * Double(i)/Double(frames)
                        let offset = d*slope + 0.0035*sin(Double(i)*0.81)
                        travel += sample(Double(i)/100,0.5+sign*d,x:x+sign*offset) ?? 0
                    }
                    precondition(gesture.phase == .active && abs(travel-sign*(length-0.04)) < 0.003)
                    lift()
                }
            }
        }
    }
}
print("Vertical swipe, jitter recovery and travel tests passed")

var strips = [Strip(enabled:true,action:.brightness),Strip(enabled:true,action:.volume),
              Strip(enabled:false,action:.seek),Strip(enabled:false,action:.keyboard)]
precondition(hitSide(0.5,0.96,strips:strips) == nil)
strips[2].enabled = true
strips[3].enabled = true
precondition(hitSide(0.5,0.96,strips:strips) == .top)
precondition(hitSide(0.5,0.08,strips:strips) == .bottom)
precondition(hitSide(0.03,0.98,strips:strips) == .left)
precondition(hitSide(0.96,0.03,strips:strips) == .right)
precondition(hitSide(0.5,0.5,strips:strips) == nil)
for side in Side.allCases {
    var g = EdgeGesture()
    g.horizontal = side.horizontal
    g.cooldown = 1.15
    for i in 0...12 {
        let position = 0.2+Double(i)*0.02
        let x = side.horizontal ? position : (side == .left ? 0.04 : 0.96)
        let y = side.horizontal ? (side == .top ? 0.96 : 0.04) : position
        let (u,v) = side.axes(x,y)
        let delta = g.move(1,1,u,v,width:0.1,time:Double(i)*0.02)
        if i >= 4 { precondition((delta ?? 0) > 0) }
    }
    precondition(g.phase == .active)
    precondition(g.move(1,1,0.04,0.5,width:0.1,time:0.3,sinceKey:1.10) == nil && g.phase == .blocked)
}
var taps = TapPair()
func touch(_ start: Double,_ side: Side = .left) -> TouchPath {
    TouchPath(side:side,id:1,start:start,u:0.05,v:0.4)
}
precondition(!taps.accept(touch(1),end:1.1,interval:0.34))
precondition(taps.accept(touch(1.2),end:1.31,interval:0.34))
precondition(!taps.accept(touch(2),end:2.08,interval:0.34))
precondition(!taps.accept(touch(2.2,.right),end:2.29,interval:0.34))
var swipe = touch(3)
swipe.track(0.06,0.72)
precondition(!taps.accept(swipe,end:3.1,interval:0.34))
precondition(swipe.acceptable)
for _ in 0...50 { strips[0].learn(0.8) }
precondition(strips[0].learned <= 0.23 && strips[0].learned > 0.18)
precondition(strips[0].tolerance(adaptive:false) == 0.18)
precondition(Strip.fit(0) == 0.14 && Strip.fit(0.9) == 0.23)
print("Four edges, cooldown, calibration, adaptive filtering, tap and haptic tests passed")

for side in Side.allCases {
    var bands = strips
    bands[0].width = 8
    bands[1].width = 17
    for direction in [-1.0,1.0] {
        let scale = SlideScale(side:side,strips:bands)
        let half = SlideScale(side:side,strips:bands,sharedSpeed:0.5)
        var g = EdgeGesture()
        g.horizontal = side.horizontal
        let start = side.horizontal ? 0.08 : 0.0
        let end = side.horizontal ? 0.83 : 1.0
        var fullTravel = 0.0, halfTravel = 0.0
        for i in 0...100 {
            let position = (direction > 0 ? start : end) + direction*(end-start)*Double(i)/100
            if let d = g.move(1,1,0.05,position,width:0.1,time:Double(i)/100) {
                fullTravel += scale.increment(d, endingAt:position)
                halfTravel += half.increment(d, endingAt:position)
            }
        }
        precondition(abs(fullTravel-direction) < 0.00001)
        precondition(abs(halfTravel-direction*0.5) < 0.00001)
    }
}
print("Full travel at 1x and 0.5x passed on all four edges in both directions")

// No audio API is invoked here. Simulate fast changes and route switches.
var gate = VolumeGate()
gate.begin(device:41,external:true,initial:0.25)
gate.offer(0.26,now:0)
precondition(gate.take(now:0,output:41)?.value == 0.26)
gate.offer(0.40,now:0.025)
gate.offer(0.62,now:0.150)
gate.offer(0.30,now:0.199)
precondition(gate.due == 0.20 && gate.take(now:0.199,output:41) == nil)
precondition(gate.take(now:0.20,output:41)?.value == 0.30)
gate.offer(0.301,now:0.21)
precondition(gate.pending == nil)
gate.offer(0.92,now:0.32)
gate.offer(0.30,now:0.33)
precondition(gate.pending == nil)
gate.offer(0.99,now:0.34)
precondition(gate.take(now:0.42,output:99) == nil)
precondition(gate.take(now:0.54,output:41) == nil && gate.device == nil)

// Continuous motion (120 Hz), including changes of direction. No lift or pause.
gate.begin(device:41,external:true,initial:0.25)
var liveWrites = [Double]()
for i in 0..<1200 {
    let time = 0.6 + Double(i)/120
    let level = Double(20 + abs((i % 120)-60))/100
    gate.offer(level,now:time)
    if let write = gate.take(now:time,output:41) {
        precondition(write.value == level)
        if let prior = liveWrites.last { precondition(time-prior >= 0.19999 && time-prior < 0.22) }
        liveWrites.append(time)
    }
}
precondition(liveWrites.count >= 48 && liveWrites.count <= 50)
precondition(gate.take(now:10.81,output:41)?.value == 0.79)
precondition(gate.take(now:10.85,output:41) == nil)
print("Live volume: immediate first write, \(liveWrites.count) updates in 10 s and final value delivered")
gate.begin(device:41,external:true,initial:0.25)
gate.offer(0.8,now:11)
precondition(gate.take(now:12,output:41) == nil)
gate.begin(device:41,external:true,initial:0.25)
gate.offer(0.8,now:13)
gate.cancel()
precondition(gate.take(now:13.16,output:41) == nil)
var writes = [Double]()
for i in 0..<1000 {
    let time = 20 + Double(i)/1000
    gate.begin(device:41,external:true,initial:0.2)
    gate.offer(0.5,now:time)
    if gate.take(now:time,output:41) != nil { writes.append(time) }
}
precondition(writes.count == 5)
for (a,b) in zip(writes,writes.dropFirst()) { precondition(b-a > 0.19999) }
gate.begin(device:9,external:false,initial:0.2)
gate.offer(0.5,now:22)
precondition(gate.take(now:22,output:9)?.value == 0.5)
print("Volume gate passed: 1200 samples coalesced, 1000 lifts limited to 5 writes, stale and rerouted writes dropped")

let shotURL = URL(fileURLWithPath:"/tmp/EdgeSlide test.png")
precondition(ShotMode.full.arguments(destination:shotURL,silent:true) == ["-x","-m","-t","png",shotURL.path])
precondition(ShotMode.area.arguments(destination:nil,silent:false) == ["-i","-c"])
precondition(ShotMode.window.arguments(destination:nil,silent:true) == ["-x","-i","-W","-c"])
for mode in ShotMode.allCases {
    let args = mode.arguments(destination:shotURL,silent:false)
    precondition(!args.contains("-c") && args.last == shotURL.path)
    precondition(!(args.contains("-m") && args.contains("-i")))
}
for action in [Shortcut.screenshot, .pause, .play] {
    var band = Strip(enabled:true,action:.off)
    band.tap = action
    let encoded = try JSONEncoder().encode(band)
    let decoded = try JSONDecoder().decode(Strip.self,from:encoded)
    precondition(decoded.tap == action)
    precondition(hitSide(0.03,0.5,strips:[decoded]+Array(strips.dropFirst())) == .left)
}
print("Screenshot destinations, selection modes and media shortcut settings passed")

do {
    var legacy = Strip(enabled:true,action:.off)
    legacy.tap = .mute
    let restored = try JSONDecoder().decode(Strip.self,from:JSONEncoder().encode(legacy))
    precondition(restored.zones.first == .mute && restored.zones.second == .mute)
    var edges = Array(repeating:restored,count:4)
    edges[0].width = 20
    edges[1].width = 10
    for side in Side.allCases {
        let i = side.rawValue
        edges[i].zones.boundary = 30
        edges[i].zones.first = .pause
        edges[i].zones.second = .screenshot
        let first = tapZone(side,position:side.horizontal ? 0.40 : 0.71,strips:edges)
        let second = tapZone(side,position:side.horizontal ? 0.42 : 0.69,strips:edges)
        precondition(edges[i].shortcut(in:first) == .pause)
        precondition(edges[i].shortcut(in:second) == .screenshot)
        var pair = TapPair()
        let a = TouchPath(side:side,id:1,start:1,u:0.03,v:0.5,zone:first)
        let b = TouchPath(side:side,id:2,start:1.2,u:0.03,v:0.51,zone:second)
        let c = TouchPath(side:side,id:3,start:1.4,u:0.03,v:0.51,zone:second)
        precondition(!pair.accept(a,end:1.07,interval:0.34))
        precondition(!pair.accept(b,end:1.27,interval:0.34))
        precondition(pair.accept(c,end:1.47,interval:0.34))
    }
    edges[0].zones.enabled = false
    precondition(edges[0].shortcut(in:tapZone(.left,position:0.8,strips:edges)) == .mute)
    var saved = try JSONDecoder().decode([Strip].self,from:JSONEncoder().encode(edges))
    saved[0].zones.enabled = true
    precondition(saved[0].zones.boundary == 30 && saved[0].zones.second == .screenshot)
    saved[0].zones.first = .off
    precondition(saved[0].responds)
    saved[0].zones.second = .off
    precondition(!saved[0].responds)
    precondition(hitSide(0.03,0.98,strips:saved) == .top)
    print("Split double-tap tests passed")
}

do {
    var clicks = ClickGuard()
    precondition(!clicks.suppress(.down,token:1,at:0))
    clicks.begin(2,at:1)
    precondition(!clicks.suppress(.up,token:2,at:1.01))
    for token: UInt64 in [2,3] {
        let t = Double(token)/5
        clicks.begin(token,at:t)
        clicks.lift(at:t+0.07)
        precondition(clicks.suppress(.down,token:token,at:t+0.08))
        precondition(clicks.suppress(.drag,token:token,at:t+0.09))
        precondition(clicks.suppress(.up,token:token,at:t+0.10))
        precondition(!clicks.swallowing)
    }
    precondition(!clicks.suppress(.down,token:4,at:0.72))
    precondition(!clicks.suppress(.down,token:3,at:0.81))
    clicks.begin(5,at:2)
    precondition(clicks.suppress(.down,token:5,at:2.05))
    clicks.cancel()
    precondition(clicks.suppress(.up,token:6,at:2.6))
    precondition(!clicks.suppress(.down,token:6,at:2.7))
    clicks.begin(7,at:3)
    precondition(!clicks.suppress(.down,token:7,at:3.4))
    print("Both tap clicks, delayed release, cancellation, timeout and independent contacts passed")
}

do {
    let name = "EdgeSlideTests." + UUID().uuidString
    let store = UserDefaults(suiteName:name)!
    defer { store.removePersistentDomain(forName:name) }
    precondition(HapticSettings.load(from:store) == HapticSettings(swipe:true,doubleTap:true))
    store.set(false,forKey:"haptics")
    precondition(HapticSettings.load(from:store) == HapticSettings(swipe:false,doubleTap:false))
    store.set(true,forKey:"haptics")
    store.set("off",forKey:"tapHaptic")
    precondition(HapticSettings.load(from:store) == HapticSettings(swipe:true,doubleTap:false))
    store.set("normal",forKey:"tapHaptic")
    store.set(try JSONEncoder().encode(["step":"silent","landmark":"silent"]),forKey:"hapticMix")
    precondition(HapticSettings.load(from:store) == HapticSettings(swipe:false,doubleTap:true))
    for swipe in [false,true] {
        for tap in [false,true] {
            let settings = HapticSettings(swipe:swipe,doubleTap:tap)
            settings.save(to:store)
            precondition(HapticSettings.load(from:store) == settings)
        }
    }
    print("Both independent switches, migration and all four saved combinations passed")
}

do {
    var h = SwipeHaptics(level:0.49)
    precondition(h.advance(to:0.496))
    for _ in 0..<1000 {
        precondition(!h.advance(to:0.494))
        precondition(!h.advance(to:0.496))
    }
    for level in [0.51,0.50,0.25,0.02,0,0.75,1] {
        precondition(h.advance(to:level))
        precondition(!h.advance(to:level))
    }
    var screen = ScreenAccess()
    precondition(screen.canAttempt(authorized:false))
    screen.denied()
    for _ in 0..<20 { precondition(!screen.canAttempt(authorized:false)) }
    precondition(screen.canAttempt(authorized:true))
    precondition(!screen.waiting)
    print("Swipe jitter and repeated screen permission requests passed")
}

do {
    for side in Side.allCases {
        var pair = TapPair()
        var first = touch(1,side)
        precondition(!first.takeTapFeedback(pair:pair,at:1.04,interval:0.34))
        precondition(!pair.accept(first,end:1.07,interval:0.34))
        var second = touch(1.2,side)
        precondition(!second.takeTapFeedback(pair:pair,at:1.201,interval:0.34))
        precondition(second.takeTapFeedback(pair:pair,at:1.216,interval:0.34))
        precondition(!second.takeTapFeedback(pair:pair,at:1.24,interval:0.34))
        precondition(pair.accept(second,end:1.25,interval:0.34))
        precondition(pair.previous == nil)
        pair.previous = first
        var adjacent = touch(1.2,side)
        adjacent.zone = .second
        precondition(!adjacent.takeTapFeedback(pair:pair,at:1.23,interval:0.34))
        var late = touch(1.4,side)
        precondition(!late.takeTapFeedback(pair:pair,at:1.43,interval:0.34))
        var moving = touch(1.2,side)
        moving.track(0.05,0.47)
        precondition(!moving.takeTapFeedback(pair:pair,at:1.23,interval:0.34))
        precondition(!pair.accept(moving,end:1.28,interval:0.34))
        pair.previous = first
        var held = touch(1.2,side)
        precondition(held.takeTapFeedback(pair:pair,at:1.22,interval:0.34))
        precondition(!pair.accept(held,end:1.45,interval:0.34))
    }
    print("In-contact double-tap pulse and independent command validation passed")
}
