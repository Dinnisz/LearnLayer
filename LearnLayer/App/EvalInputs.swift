//
//  EvalInputs.swift
//  LearnLayer
//

import Foundation

/// What an evaluation launch prints when the JSON it reads is missing.
/// Long runs wait on the network, which the system does not count as activity,
/// so they are started under `caffeinate -i` or the Mac sleeps halfway through.
enum EvalInputs {
    static func missingFile(command: String, fileName: String, directory: URL, expected: String) -> String {
        """
        \(command): missing \(directory.appendingPathComponent(fileName).path).
        Expected \(expected).
        Keep the Mac awake for the whole run with: caffeinate -i <LearnLayer> \(command)
        """
    }

    static func unreadableFile(command: String, url: URL, expected: String) -> String {
        """
        \(command): \(url.path) could not be read.
        Expected \(expected).
        Keep the Mac awake for the whole run with: caffeinate -i <LearnLayer> \(command)
        """
    }

    static func missingAPIKey(command: String) -> String {
        "\(command): no OpenRouter API key in the Keychain. The JSON input was found."
    }
}
