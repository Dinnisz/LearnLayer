import Foundation
import Testing
@testable import LearnLayer

/// The unified LearnLayer window: sidebar sections, deep links, ⌘, , the saved section and the labels.
@Suite @MainActor
struct HomeWindowTests {
    private func freshDefaults() -> UserDefaults {
        let name = "home-window-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func openers(counting opened: @escaping () -> Void = {}) -> WindowRouter.Openers {
        WindowRouter.Openers(home: opened, raisesWindow: false)
    }

    private func catalog() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("LearnLayer/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(json?["strings"] as? [String: Any])
    }

    private func translation(_ entry: Any?, _ language: String) -> String? {
        let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any]
        let unit = (localizations?[language] as? [String: Any])?["stringUnit"] as? [String: Any]
        return unit?["value"] as? String
    }

    // MARK: Sidebar

    @Test func sidebarHasThreeGroupsOfTenSections() {
        #expect(HomeRoute.Group.allCases.count == 3)
        #expect(HomeRoute.Group.study.routes == [.memory, .documents])
        #expect(HomeRoute.Group.account.routes == [.account, .plan])
        #expect(HomeRoute.Group.settings.routes == [.general, .permissions, .ai, .data])
        #expect(HomeRoute.Group.allCases.flatMap(\.routes) == HomeRoute.allCases)
    }

    @Test func everyRouteBelongsToTheGroupThatListsIt() {
        for route in HomeRoute.allCases {
            #expect(route.group.routes.contains(route))
        }
    }

    @Test func settingsRoutesMapToSettingsPagesAndBack() {
        #expect(HomeRoute.Group.settings.routes.allSatisfy { $0.settingsSection != nil })
        #expect(HomeRoute.plan.settingsSection == .plan)
        for route in [HomeRoute.memory, .documents, .account] { #expect(route.settingsSection == nil) }
        for section in SettingsSection.allCases {
            #expect(HomeRoute(section).settingsSection == section)
        }
    }

    @Test func shortcutsFollowTheSidebarOrder() {
        #expect(HomeRoute.memory.shortcutDigit == 1)
        #expect(HomeRoute.documents.shortcutDigit == 2)
        #expect(HomeRoute.ai.shortcutDigit == 7)
        #expect(HomeRoute.data.shortcutDigit == 8)
        #expect(Set(HomeRoute.allCases.compactMap(\.shortcutDigit)) == Set(1...8))
    }

    // MARK: Selection

    @Test func aDeepLinkSelectsItsSection() {
        let navigator = HomeNavigator(defaults: freshDefaults())
        var opened = 0
        let ops = openers { opened += 1 }
        let cases: [(String, HomeRoute)] = [
            ("learnlayer://memory", .memory), ("learnlayer://documents", .documents),
            ("learnlayer://today", .memory), ("learnlayer://topics", .documents), ("learnlayer://brain", .memory),
            ("learnlayer://reviews", .memory), ("learnlayer://account", .account), ("learnlayer://plan", .plan),
            ("learnlayer://settings/general", .general), ("learnlayer://settings/permissions", .permissions),
            ("learnlayer://settings/ai", .ai), ("learnlayer://settings/data", .data),
            // Old paths.
            ("learnlayer://settings", .general), ("learnlayer://settings/plan", .plan), ("learnlayer://folders", .documents),
        ]
        for (link, expected) in cases {
            #expect(WindowRouter.handle(URL(string: link)!, navigator: navigator, openers: ops))
            #expect(navigator.route == expected, "\(link)")
        }
        #expect(opened == cases.count)
    }

    @Test func commaOpensGeneralSettings() {
        let navigator = HomeNavigator(defaults: freshDefaults())
        navigator.select(.memory)
        var opened = 0
        WindowRouter.showSettings(navigator: navigator, openers: openers { opened += 1 })
        #expect(navigator.route == .general)
        #expect(opened == 1)
    }

    @Test func openingWithoutARouteKeepsTheLastSection() {
        let navigator = HomeNavigator(defaults: freshDefaults())
        navigator.select(.permissions)
        var opened = 0
        WindowRouter.showHome(nil, navigator: navigator, openers: openers { opened += 1 })
        #expect(navigator.route == .permissions)
        #expect(opened == 1)
    }

    @Test func theSelectedSectionIsSaved() {
        let defaults = freshDefaults()
        #expect(HomeNavigator(defaults: defaults).route == .memory)
        HomeNavigator(defaults: defaults).select(.documents)
        #expect(defaults.string(forKey: HomeNavigator.defaultsKey) == "documents")
        #expect(HomeNavigator(defaults: defaults).route == .documents)
        defaults.set("reviews", forKey: HomeNavigator.defaultsKey)
        #expect(HomeNavigator(defaults: defaults).route == .memory)
    }

    @Test func anUnknownSavedSectionFallsBackToMemory() {
        let defaults = freshDefaults()
        defaults.set("nowhere", forKey: HomeNavigator.defaultsKey)
        #expect(HomeNavigator(defaults: defaults).route == .memory)
    }

    @Test func theOldSettingsTabIsUsedOnceWhenNothingIsSaved() {
        let defaults = freshDefaults()
        defaults.set("permissions", forKey: "settingsTab")
        #expect(HomeNavigator(defaults: defaults).route == .permissions)
        defaults.set("ai", forKey: HomeNavigator.defaultsKey)
        #expect(HomeNavigator(defaults: defaults).route == .ai)
    }

    @Test func documentsAndMemoryPointTheScreensAtThemselves() {
        let navigator = HomeNavigator(defaults: freshDefaults())
        navigator.select(.memory)
        #expect(BrainNavigator.shared.section == .brain)
        navigator.select(.documents)
        #expect(BrainNavigator.shared.section == .folders)
        #expect(BrainNavigator.shared.openFolder == nil)
    }

    // MARK: Launch argument

    @Test func homeRouteLaunchArgumentPicksASection() {
        #expect(HomeLaunch.parse(["LearnLayer", "-homeRoute", "reviews"]) == .memory)
        #expect(HomeLaunch.parse(["LearnLayer", "-homeRoute", "memory"]) == .memory)
        #expect(HomeLaunch.parse(["-homeRoute", "AI"]) == .ai)
        #expect(HomeLaunch.parse(["-settingsShot", "plan"]) == .plan)
        #expect(HomeLaunch.parse(["-homeRoute", "nowhere"]) == nil)
        #expect(HomeLaunch.parse(["-homeRoute"]) == nil)
        #expect(HomeLaunch.parse([]) == nil)
    }

    // MARK: Labels

    @Test func sidebarLabelsExistInEuropeanPortugueseAndEnglish() throws {
        let strings = try catalog()
        let expected: [String: String] = [
            "Study": "Estudo", "Memory": "Memória", "Documents": "Documentos",
            "Account": "Conta", "Plan & usage": "Plano e uso",
            "Settings": "Definições", "General": "Geral", "Permissions": "Permissões", "AI": "IA",
            "Data & Privacy": "Dados e privacidade",
        ]
        var keys = Set(HomeRoute.allCases.map(\.titleKey))
        keys.formUnion(HomeRoute.Group.allCases.map(\.titleKey))
        for key in keys {
            // The English text is the key itself (development region en).
            #expect(!key.isEmpty)
            let portuguese = translation(strings[key], "pt-PT")
            #expect(portuguese != nil, "“\(key)” has no pt-PT text")
            if let want = expected[key] { #expect(portuguese == want, "“\(key)”") }
        }
        #expect(keys.isSubset(of: Set(expected.keys)))
    }

    @Test func newWindowStringsReadAsEuropeanPortuguese() throws {
        let strings = try catalog()
        let brazilian = ["tela", "você", "usuário", "arquivo", "salvar", "configurações", "mouse", "celular", "deletar", "senha"]
        let keys = [
            "Study", "Account", "Settings", "Today", "Topics", "Brain", "Reviews", "Memory", "Documents", "Plan & usage", "General",
            "Permissions", "AI", "Data & Privacy", "Due today", "Weak spots", "Profile", "This Mac",
            "Everything you study stays on this Mac.", "Who is using LearnLayer on this Mac.",
            "Signing in will keep your plan and your topics on every Mac.", "Accounts aren’t available yet.",
            "Your data", "Delete local data", "Remove what LearnLayer saved on this Mac.", "Open Data & Privacy",
            "Coming soon", "Open window",
        ]
        for key in keys {
            let text = try #require(translation(strings[key], "pt-PT"), "“\(key)” has no pt-PT text")
            for word in brazilian { #expect(!text.lowercased().contains(word), "“\(key)” reads Brazilian: \(word)") }
        }
    }
}
