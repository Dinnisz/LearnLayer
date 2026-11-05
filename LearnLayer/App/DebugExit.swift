//
//  DebugExit.swift
//  LearnLayer
//

#if DEBUG
import Foundation

/// Ends a debug launch. `NSApp.terminate` only posts a quit: a nested run
/// loop, or a window that is still opening, swallows it, and the process
/// prints nothing and never ends.
enum DebugExit {
    static func finish(_ message: String? = nil) -> Never {
        if let message, !message.isEmpty {
            fputs(message, stdout)
            if !message.hasSuffix("\n") { fputs("\n", stdout) }
        }
        fflush(stdout)
        fflush(stderr)
        exit(EXIT_SUCCESS)
    }
}

/// Debug launches take paths (`-evalDir /some/dir`) that AppKit would open as
/// documents, and that open can sit on a panel before the check runs.
enum DebugLaunch {
    static var ignoresDocuments: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-selfTest") || arguments.contains("-evalDir")
            || arguments.contains("-layoutCheck") || arguments.contains("-stageCheck")
            || arguments.contains("-mathCheck") || arguments.contains("-vectorCheck") || arguments.contains("-voiceCheck")
            || arguments.contains("-mascotDemo") || arguments.contains("-openQuestion") || arguments.contains("-timeRead")
            || arguments.contains("-figure3DDemo") || arguments.contains("-solveHeadless") || arguments.contains("-render3D")
    }

    /// Runs from the reader window's launch task, so a reader must open at launch.
    static var needsReaderWindow: Bool {
        OpenQuestionLaunch.isRequested || SelfTest.isRequested || VoiceCheck.isRequested || DemoScript.isRequested
            || ProcessInfo.processInfo.arguments.contains("-layoutCheck")
    }
}
#endif
