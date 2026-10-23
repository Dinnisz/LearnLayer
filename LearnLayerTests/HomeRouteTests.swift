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
        #expect(parse("learnlayer://brain") == .brain)
        #expect(parse("learnlayer://topics") == .topics)
        #expect(parse("learnlayer://account") == .account)
        #expect(parse("learnlayer://today") == .today)
        #expect(parse("learnlayer://reviews") == .reviews)
        #expect(parse("learnlayer://plan") == .plan)
    }

    @Test func theOldFoldersNameStillWorks() {
        #expect(parse("learnlayer://folders") == .topics)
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

    @Test func routesPointAtTheRightPlaces() {
        #expect(HomeRoute.permissions.target == .settings(.permissions))
        #expect(HomeRoute.ai.target == .settings(.ai))
        #expect(HomeRoute.plan.target == .settings(.plan))
        #expect(HomeRoute.account.target == .settings(.plan))
        #expect(HomeRoute.topics.target == .brain(.folders))
        #expect(HomeRoute.brain.target == .brain(.brain))
        #expect(HomeRoute.today.target == .panel(.today))
        #expect(HomeRoute.reviews.target == .panel(.reviews))
    }

    @Test func theRoutesAreTheTenOfThePlan() {
        #expect(Set(HomeRoute.allCases.map(\.rawValue)) == ["today", "topics", "brain", "reviews", "account", "plan", "general", "permissions", "ai", "data"])
    }

    @Test func everySettingsRouteMatchesASettingsSection() {
        for route in HomeRoute.allCases {
            if case .settings(let section) = route.target {
                #expect(SettingsSection.allCases.contains(section))
            }
        }
    }
}
