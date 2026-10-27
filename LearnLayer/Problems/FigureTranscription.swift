//
//  FigureTranscription.swift
//  LearnLayer
//

import Foundation

/// Reading a figure is the one thing that needs a strong model's eyes; it
/// is cheap on its own. The transcription then lets the fast model solve.
enum FigureTranscription {
    static let version = "2"

    static func system(language: String) -> String {
        """
        You read figures in exam papers for a tutor who cannot see them. Transcribe \
        the figure(s) the questions rely on, faithfully and completely, in \(language):
        - circuits: every component with its label and value, and every connection \
        (which terminals or nodes it joins), sources with polarity, gates with their \
        inputs and output, flip-flops with their pins (J, K, D, T, clock and edge) \
        and where each pin connects;
        - timing diagrams: every row and its levels per interval;
        - graphs: axes, units, key points; tables: every cell; state diagrams: \
        every state, transition, input/output label.
        \(OptionFigures.transcriptionRule)
        Do not solve anything. Reply with JSON only: {"figure": "<transcription>"}.
        """
    }

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["figure"],
        "properties": ["figure": ["type": "string"]],
    ]

    struct Reply: Decodable { let figure: String }
}
