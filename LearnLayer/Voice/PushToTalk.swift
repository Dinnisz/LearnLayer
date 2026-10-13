//
//  PushToTalk.swift
//  LearnLayer
//

import Foundation

/// The key the student holds to talk. There is no wake word: a turn starts
/// from the microphone button, or from this key going down.
enum TalkKey: String, CaseIterable, Equatable {
    case option
    case function

    static func resolved(_ stored: String?) -> TalkKey {
        guard let stored, let key = TalkKey(rawValue: stored) else { return .option }
        return key
    }

    /// Left and right Option, or the Fn key. `flagsChanged` reports these codes.
    var codes: Set<UInt16> {
        switch self {
        case .option: return [58, 61]
        case .function: return [63]
        }
    }

    func isDown(_ event: TalkKeyEvent) -> Bool {
        switch self {
        case .option: return event.option
        case .function: return event.function
        }
    }
}

/// A key event reduced to what push-to-talk needs. No AppKit types.
struct TalkKeyEvent: Equatable {
    enum Kind: Equatable {
        case flagsChanged
        case keyDown
        case keyUp
    }

    var kind: Kind
    var keyCode: UInt16
    var option: Bool
    var function: Bool
    var command: Bool
    var control: Bool
    var isRepeat: Bool
}

/// Hold the configured key to record, release it to send.
enum PushToTalk {
    enum Decision: Equatable {
        /// Not this key.
        case ignore
        /// This key, but a text field or a Command/Control chord owns it.
        case pass
        /// The key went down. Start recording.
        case begin
        /// The microphone button is already recording. Release will send.
        case adopt
        /// The key is still down. A repeat does not start another turn.
        case sustain
        /// The key came up. Send what was said.
        case end
    }

    static func decision(key: TalkKey, event: TalkKeyEvent, holding: Bool, listening: Bool, textInput: Bool) -> Decision {
        guard event.kind == .flagsChanged, !event.isRepeat else {
            return holding && event.isRepeat ? .sustain : .ignore
        }
        let down = key.isDown(event)
        guard key.codes.contains(event.keyCode) else {
            // The key-up can arrive under another code. Still end the hold.
            if holding, !down { return .end }
            return .ignore
        }
        if down {
            if (event.command || event.control), !holding { return .pass }
            if textInput, !holding { return .pass }
            if holding { return .sustain }
            if listening { return .adopt }
            return .begin
        }
        return holding ? .end : .ignore
    }
}
