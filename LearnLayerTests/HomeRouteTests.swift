import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct HomeRouteTests {
    private func parse(_ string: String) -> HomeRoute? { HomeRoute.parse(URL(string: string)!) }

    @Test func everyRouteRoundTripsThroughItsURL() {
        for route in HomeRoute.allCases {
            let parsed = HomeRoute.parse(route.url)
            if route == .account { #expect(parsed == .account) } else { #expect(parsed == route, "\(route) → \(route.url)") }
        }
    }

    @Test func parsesSettingsLinks() {
        #expect(parse("learnlayer://settings/permissions") == .permissions)
        #expect(parse("learnlayer://settings/ai") == .ai)
        #expect(parse("learnlayer://settings/data") == .data)
        #expect(parse("learnlayer://settings/general") == .general)
        #expect(parse("learnlayer://settings/plan") == .plan)
        #expect(parse("learnlayer://settings") == .general)
        #expect(parse("learnlayer://settings/") == .general)
    }

    @Test func parsesTheOtherPlaces() {
        #expect(parse("learnlayer://memory") == .memory)
        #expect(parse("learnlayer://documents") == .documents)
        #expect(parse("learnlayer://brain") == .memory)
        #expect(parse("learnlayer://topics") == .documents)
        #expect(parse("learnlayer://account") == .account)
        #expect(parse("learnlayer://today") == .memory)
        #expect(parse("learnlayer://reviews") == .memory)
        #expect(parse("learnlayer://plan") == .plan)
    }

    @Test func theOldFoldersNameStillWorks() {
        #expect(parse("learnlayer://folders") == .documents)
    }

    @Test func ignoresCase() {
        #expect(parse("LearnLayer://Settings/Permissions") == .permissions)
    }

    @Test func rejectsWhatItDoesNotKnow() {
        #expect(parse("https://settings/permissions") == nil)
        #expect(parse("learnlayer://") == nil)
        #expect(parse("learnlayer://nowhere") == nil)
        #expect(parse("learnlayer://settings/nowhere") == nil)
        #expect(parse("learnlayer://settings/permissions/extra") == nil)
        #expect(parse("learnlayer://brain/extra") == nil)
        // Settings pages are reached through settings/, not on their own.
        #expect(parse("learnlayer://permissions") == nil)
        #expect(parse("learnlayer://ai") == nil)
    }

    @Test func theRoutesAreTheTenOfThePlan() {
        #expect(Set(HomeRoute.allCases.map(\.rawValue)) == ["memory", "documents", "account", "plan", "general", "permissions", "ai", "data"])
    }

    @Test func everySettingsRouteMatchesASettingsSection() {
        // Routes → sections, and back again.
        for route in HomeRoute.allCases {
            if let section = route.settingsSection { #expect(HomeRoute(section) == route) }
        }
        for section in SettingsSection.allCases {
            #expect(HomeRoute(section).settingsSection == section)
        }
    }
}
