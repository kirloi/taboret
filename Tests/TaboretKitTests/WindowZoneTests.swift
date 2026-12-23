import CoreGraphics
import Foundation
import Testing
@testable import TaboretKit

@Suite struct WindowZoneTests {
    // A second screen, left of the main one: negative and odd numbers.
    let screen = CGRect(x: -1727, y: 25, width: 1727, height: 1051)
    let window = CGRect(x: 0, y: 0, width: 800, height: 600)
    private func zone(_ name: String) -> WindowZone { WindowZone.ready.first { $0.name == name }! }

    @Test(arguments: [0.0, 10.0]) func everythingStaysOnTheScreen(gap: Double) {
        for zone in WindowZone.ready {
            let frame = zone.frame(for: window, in: screen, gap: gap)
            #expect(screen.contains(frame), "\(zone.name)")
            #expect(frame.width > 0 && frame.height > 0)
        }
    }

    @Test func neighboursMeetExactly() {
        func f(_ name: String, _ gap: CGFloat = 0) -> CGRect { zone(name).frame(for: window, in: screen, gap: gap) }
        #expect(f("Left half").maxX == f("Right half").minX)
        #expect(f("Left third").maxX == f("Centre third").minX && f("Centre third").maxX == f("Right third").minX)
        #expect(f("Maximise") == screen)
        #expect(f("Right half", 10).minX - f("Left half", 10).maxX == 10)
        #expect(f("Left half", 10).minX - screen.minX == 10)
    }

    @Test func centreKeepsTheSizeUnlessTooBig() {
        let centre = zone("Centre, same size")
        #expect(centre.frame(for: window, in: screen).size == window.size)
        let huge = CGRect(x: 0, y: 0, width: 5000, height: 5000)
        #expect(centre.frame(for: huge, in: screen).size == screen.size)
        let fixed = WindowPlan().zones[4].frame(for: window, in: screen)
        #expect(fixed.size == CGSize(width: 1200, height: 720) && abs(fixed.midX - screen.midX) <= 1 && abs(fixed.midY - screen.midY) <= 1)
    }

    @Test func aNewPlanHasFiveZonesAndNoShortcuts() {
        let plan = WindowPlan()
        #expect(plan.zones.map(\.name) == ["Left half", "Right half", "Bottom left", "Maximise", "Centre"])
        #expect(plan.zones.allSatisfy { $0.shortcut == nil } && plan.nextScreen == nil && plan.putBack == nil)
    }

    @Test func edgesDoWhatTheyAreToldAndCornersFallBack() {
        var plan = WindowPlan()
        func at(_ x: CGFloat, _ y: CGFloat) -> String? { plan.zone(at: CGPoint(x: screen.minX + x, y: screen.minY + y), in: screen)?.name }
        #expect(at(0, 500) == "Left half" && at(1726, 500) == "Right half" && at(800, 0) == "Maximise")
        #expect(at(0, 1040) == "Bottom left" && at(800, 1050) == nil && at(800, 500) == nil && at(-50, 500) == nil)
        #expect(at(0, 10) == "Left half" && at(20, 0) == "Maximise")
        let corner = zone("Top left")
        plan.zones.append(corner)
        plan[.topLeft] = corner.id
        plan[.right] = nil
        #expect(at(0, 10) == "Top left" && at(20, 0) == "Top left" && at(1726, 500) == nil)
        plan.remove(corner.id)
        #expect(at(0, 10) == "Left half" && plan[.topLeft] == nil)
    }

    @Test func drawnCellsGoAnyWayAndStayInside() {
        #expect(WindowZone.Cells(from: (8, 5), to: (4, 2)) == .init(column: 4, row: 2, width: 5, height: 4))
        #expect(WindowZone.Cells(from: (-3, -1), to: (99, 99)) == .init(column: 0, row: 0, width: 12, height: 6))
    }

    @Test func savesReadsAndRefusesBadFiles() throws {
        var plan = WindowPlan()
        plan.zones[0].shortcut = Shortcut(keyCode: 123, modifiers: 6144, label: "⌃⌥←")
        #expect(WindowPlan.read(try JSONEncoder().encode(plan)) == plan)
        let same = Shortcut(keyCode: 123, modifiers: 6144, label: "other"), first = WindowAction.zone(plan.zones[0].id)
        #expect(plan.user(of: same, besides: .putBack) == first && plan.user(of: same, besides: first) == nil)
        plan.zones[0].cells?.width = 40
        #expect(WindowPlan.read(try JSONEncoder().encode(plan)) == nil)
        #expect(WindowPlan.read(Data("{}".utf8)) == nil)
    }
}
