//
//  KeyPress.swift
//  MTMR
//
//  Created by Anton Palgunov on 17/03/2018.
//  Copyright © 2018 Anton Palgunov. All rights reserved.
//

import Cocoa
import CoreAudio
import AudioToolbox

protocol KeyPress {
    var keyCode: CGKeyCode { get }
    func send()
}

struct GenericKeyPress: KeyPress {
    var keyCode: CGKeyCode
}

extension KeyPress {
    func send() {
        let src = CGEventSource(stateID: .hidSystemState)
        let keyDown = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false)

        let loc: CGEventTapLocation = .cghidEventTap
        keyDown?.post(tap: loc)
        keyUp?.post(tap: loc)
    }
}

func HIDPostAuxKey(_ key: Int32) {
    // Try MediaRemote first (works for browsers like YouTube), fall back to CGEvent
    if !sendMediaRemoteCommand(forKeyCode: key) {
        postMediaKeyEvent(keyCode: key)
    }
}

// MARK: - MediaRemote (system-wide media control including browsers)

private func sendMediaRemoteCommand(forKeyCode key: Int32) -> Bool {
    // Map NX_KEYTYPE to MRMediaRemoteCommand
    let command: UInt32
    switch key {
    case NX_KEYTYPE_PLAY:           command = 2  // togglePlayPause
    case NX_KEYTYPE_NEXT:           command = 4  // nextTrack
    case NX_KEYTYPE_PREVIOUS:       command = 5  // previousTrack
    case NX_KEYTYPE_FAST:           command = 4  // nextTrack
    case NX_KEYTYPE_REWIND:         command = 5  // previousTrack
    default: return false
    }

    guard let bundle = CFBundleCreate(kCFAllocatorDefault,
            NSURL(fileURLWithPath: "/System/Library/PrivateFrameworks/MediaRemote.framework")),
          let pointer = CFBundleGetFunctionPointerForName(bundle, "MRMediaRemoteSendCommand" as CFString)
    else { return false }

    typealias MRSendCommandFunc = @convention(c) (UInt32, AnyObject?) -> Bool
    let sendCommand = unsafeBitCast(pointer, to: MRSendCommandFunc.self)
    _ = sendCommand(command, nil)
    return true
}

// MARK: - CGEvent fallback for non-media HID keys

func postMediaKeyEvent(keyCode: Int32) {
    // Key down
    let keyDown = NSEvent.otherEvent(
        with: .systemDefined,
        location: .zero,
        modifierFlags: NSEvent.ModifierFlags(rawValue: 0xa00),
        timestamp: 0,
        windowNumber: 0,
        context: nil,
        subtype: 8,
        data1: Int(keyCode << 16 | 0xa00),
        data2: -1
    )
    keyDown?.cgEvent?.post(tap: .cghidEventTap)

    // Key up
    let keyUp = NSEvent.otherEvent(
        with: .systemDefined,
        location: .zero,
        modifierFlags: NSEvent.ModifierFlags(rawValue: 0xb00),
        timestamp: 0,
        windowNumber: 0,
        context: nil,
        subtype: 8,
        data1: Int(keyCode << 16 | 0xb00),
        data2: -1
    )
    keyUp?.cgEvent?.post(tap: .cghidEventTap)
}

// MARK: - Key Combo (e.g. Cmd+1)

func debugLog(_ msg: String) {
    let path = "/tmp/mtmr_debug.log"
    let line = "\(Date()): \(msg)\n"
    if let data = line.data(using: .utf8) {
        if FileManager.default.fileExists(atPath: path) {
            if let fh = FileHandle(forWritingAtPath: path) {
                fh.seekToEndOfFile()
                fh.write(data)
                fh.closeFile()
            }
        } else {
            FileManager.default.createFile(atPath: path, contents: data)
        }
    }
}

func sendKeyCombo(keyCode: CGKeyCode, modifiers: CGEventFlags) {
    let trusted = AXIsProcessTrusted()
    debugLog("sendKeyCombo keyCode=\(keyCode) trusted=\(trusted)")

    let src = CGEventSource(stateID: .hidSystemState)
    guard let keyDown = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
          let keyUp = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) else {
        debugLog("Failed to create CGEvent")
        return
    }
    keyDown.flags = modifiers
    keyUp.flags = modifiers
    keyDown.post(tap: .cgSessionEventTap)
    keyUp.post(tap: .cgSessionEventTap)
    debugLog("Posted key events for keyCode=\(keyCode)")
}

func typeText(_ text: String) {
    // Copy to clipboard, then paste with Cmd+V
    let pasteboard = NSPasteboard.general
    let oldContents = pasteboard.string(forType: .string)
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
    sendKeyCombo(keyCode: 9, modifiers: .maskCommand) // Cmd+V
    // Restore old clipboard after a short delay
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
        pasteboard.clearContents()
        if let old = oldContents {
            pasteboard.setString(old, forType: .string)
        }
    }
}

func sendKeyComboThenEnter(keyCode: CGKeyCode) {
    sendKeyCombo(keyCode: keyCode, modifiers: .maskCommand)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
        sendKeyCombo(keyCode: 36, modifiers: []) // 36 = Return/Enter
    }
}

// MARK: - Direct Volume Control

func adjustVolume(by step: Float32) {
    let deviceID = getDefaultOutputDeviceID()
    guard deviceID != AudioObjectID(0) else { return }

    var volume = getSystemVolume(deviceID: deviceID)
    volume = max(0.0, min(1.0, volume + step))

    setSystemVolume(deviceID: deviceID, volume: volume)
}

private func getDefaultOutputDeviceID() -> AudioObjectID {
    var deviceID: AudioObjectID = AudioObjectID(0)
    var size: UInt32 = UInt32(MemoryLayout<AudioObjectID>.size)
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
    return deviceID
}

private func getSystemVolume(deviceID: AudioObjectID) -> Float32 {
    var volume: Float32 = 0.5
    var size: UInt32 = UInt32(MemoryLayout<Float32>.size)
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )
    AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume)
    return volume
}

private func setSystemVolume(deviceID: AudioObjectID, volume: Float32) {
    var vol = volume
    let size: UInt32 = UInt32(MemoryLayout<Float32>.size)
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )

    // Handle mute
    var muteVal: Int = (vol == 0.0) ? 1 : 0
    var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )
    let muteSize: UInt32 = UInt32(MemoryLayout<Int>.size)
    AudioObjectSetPropertyData(deviceID, &muteAddress, 0, nil, muteSize, &muteVal)
    AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &vol)
}

// MARK: - Direct Brightness Control

func adjustBrightness(by step: Float) {
    let current = Float(CoreDisplay_Display_GetUserBrightness(0))
    let newLevel = max(0.0, min(1.0, current + step))
    CoreDisplay_Display_SetUserBrightness(0, Double(newLevel))
}
