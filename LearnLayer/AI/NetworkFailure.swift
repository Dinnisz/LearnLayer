//
//  NetworkFailure.swift
//  LearnLayer
//

import Foundation

/// A dropped connection or a gateway error. It is not a wrong answer, so a
/// paper run retries it instead of saving the message as the result.
enum NetworkFailure {
    static let messagePrefix = "network: "

    static func isRetryable(urlCode: URLError.Code) -> Bool {
        switch urlCode {
        case .timedOut, .cannotFindHost, .cannotConnectToHost, .networkConnectionLost,
             .dnsLookupFailed, .notConnectedToInternet, .internationalRoamingOff,
             .callIsActive, .dataNotAllowed, .cannotLoadFromNetwork,
             .secureConnectionFailed, .resourceUnavailable, .backgroundSessionWasDisconnected:
            return true
        default:
            return false
        }
    }

    static func isRetryable(status: Int) -> Bool {
        [408, 429, 500, 502, 503, 504, 520, 521, 522, 523, 524].contains(status)
    }

    static func isRetryableMessage(_ message: String) -> Bool {
        message.hasPrefix(messagePrefix)
    }
}
