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
for delay in [0.0,0.12,0.299] {
    precondition(sample(0,0.3,key:delay) == nil && !locked())
    precondition(sample(0.6,0.4) == nil && sample(0.7,0.6) == nil)
    lift()
}
for x in [0.04,0.96] {
    precondition(sample(0,0.3,x:x,key:0.31) == nil && locked())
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
