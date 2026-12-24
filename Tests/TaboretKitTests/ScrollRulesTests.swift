import Foundation
import Testing
@testable import TaboretKit

@Suite struct ScrollRulesTests {
    let general = ScrollFeel(speed: 3, glide: 0.2, reversed: true)

    @Test func smoothsEverywhereWithoutRules() {
        let rule = ScrollRules().rule(for: "a", general: general)
        #expect(rule.isSmooth && rule.feel == general)
        #expect(ScrollRules().rule(for: nil, general: general).isSmooth)
    }

    @Test func leavesAnExcludedAppAloneButKeepsItsDirection() {
        var rules = ScrollRules()
        rules.add("a", feel: general)
        #expect(!rules.rule(for: "a", general: general).isSmooth)
        #expect(rules.rule(for: "a", general: general).feel.reversed)
        #expect(rules.rule(for: "b", general: general).isSmooth)
        rules.apps[0].feel.reversed = false
        #expect(!rules.rule(for: "a", general: general).feel.reversed)
    }

    @Test func smoothsOnlyTheListed() {
        var rules = ScrollRules()
        rules.onlyListed = true
        rules.add("a", feel: general)
        #expect(rules.rule(for: "a", general: general).isSmooth)
        #expect(!rules.rule(for: "b", general: general).isSmooth)
        #expect(!rules.rule(for: nil, general: general).isSmooth)
    }

    @Test func followsTheGeneralFeelUnlessItHasItsOwn() {
        var rules = ScrollRules()
        rules.onlyListed = true
        rules.add("a", feel: ScrollFeel(speed: 1))
        #expect(rules.rule(for: "a", general: general).feel == general)
        rules.apps[0].way = .own
        #expect(rules.rule(for: "a", general: general).feel.speed == 1)
    }

    @Test func addsAnAppOnceAndSurvivesSaving() throws {
        var rules = ScrollRules()
        rules.add("a", feel: general)
        rules.add("a", feel: ScrollFeel())
        #expect(rules.apps.count == 1)
        #expect(try JSONDecoder().decode(ScrollRules.self, from: JSONEncoder().encode(rules)) == rules)
    }
}
