import Cocoa
import AudioToolbox
import CoreAudio

enum Levels {
    static func property(_ selector: AudioObjectPropertySelector, output: Bool = true) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: output ? kAudioDevicePropertyScopeOutput : kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
    static func read<T>(_ device: AudioObjectID, _ address: AudioObjectPropertyAddress, _ initial: T) -> T? {
        var address = address, result = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutableBytes(of: &result) {
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0.baseAddress!)
        }
        return status == noErr ? result : nil
    }
    static var device: AudioObjectID {
        read(AudioObjectID(kAudioObjectSystemObject), property(kAudioHardwarePropertyDefaultOutputDevice, output: false), UInt32(0)) ?? 0
    }
    static var volume: AudioObjectPropertyAddress { property(kAudioHardwareServiceDeviceProperty_VirtualMainVolume) }
    static var mute: AudioObjectPropertyAddress { property(kAudioDevicePropertyMute) }
    static func external(_ id: AudioObjectID) -> Bool {
        let key = property(kAudioDevicePropertyTransportType, output:false)
        return read(id,key,UInt32(0)) != kAudioDeviceTransportTypeBuiltIn
    }
    static func volumeLevel(_ id: AudioObjectID) -> Double? {
        guard id != 0, let value = read(id, volume, Float(0)), (0...1).contains(value) else { return nil }
        return read(id,mute,UInt32(0)) == 1 ? 0 : Double(value)
    }
    static func writeVolume(_ request: VolumeGate.Write) -> Bool {
        let id = request.device
        guard id != 0, id == device else { return false }
        var level = Float(request.value)
        var address = volume
        guard AudioObjectSetPropertyData(id,&address,0,nil,4,&level) == noErr else { return false }
        if level > 0 && read(id,mute,UInt32(0)) == 1 {
            // Never unmute a stale higher level while an accessory is still
            // acknowledging an asynchronous volume change.
            guard device == id, let actual = read(id,volume,Float(0)),
                  actual <= level + 0.01 else { return false }
            var off: UInt32 = 0
            address = mute
            return AudioObjectSetPropertyData(id,&address,0,nil,4,&off) == noErr
        }
        return true
    }
    static var display: CGDirectDisplayID {
        NSScreen.screens.compactMap { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value }
            .first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }
    static func get(_ control: Control) -> Double? {
        var v: Float = 0
        switch control {
        case .brightness:
            guard readLight(display, &v) == 0 else { return nil }
        case .volume: return volumeLevel(device)
        case .keyboard: guard keyboardLevel(&v,0) != 0 else { return nil }
        case .player, .seek, .off: return nil
        }
        return (0...1).contains(v) ? Double(v) : nil
    }
    static func set(_ control: Control, _ level: Double) -> Bool {
        var v = Float(level)
        switch control {
        case .brightness: return writeLight(display, v) == 0
        case .volume: return false // All device writes must go through VolumeGate.
        case .keyboard: return keyboardLevel(&v,1) != 0
        case .player, .seek, .off: return false
        }
    }
}

// Observe the current output only. Reattach listeners when routing changes.
final class SoundObserver {
    private var removals: [() -> Void] = []
    private(set) var needsPolling = false
    var routeChanged: () -> Void = {}
    private let changed: () -> Void
    init(changed: @escaping () -> Void) { self.changed = changed }

    private func listen(_ id: AudioObjectID, _ key: AudioObjectPropertyAddress,
                        _ callback: @escaping AudioObjectPropertyListenerBlock) {
        var address = key
        guard AudioObjectAddPropertyListenerBlock(id, &address, .main, callback) == noErr else {
            needsPolling = true
            return
        }
        removals.append {
            AudioObjectRemovePropertyListenerBlock(id, &address, .main, callback)
        }
    }

    func start() {
        stop()
        needsPolling = false
        let system = AudioObjectID(kAudioObjectSystemObject)
        listen(system, Levels.property(kAudioHardwarePropertyDefaultOutputDevice, output:false)) { [weak self] _,_ in
            self?.routeChanged()
            self?.start()
            self?.changed()
        }
        let device = Levels.device
        guard device != 0 else { needsPolling = true; return }
        for key in [Levels.volume, Levels.mute] {
            listen(device, key) { [weak self] _,_ in self?.changed() }
        }
    }

    func stop() {
        removals.forEach { $0() }
        removals.removeAll()
    }
    deinit { stop() }
}
