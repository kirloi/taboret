import CoreGraphics
import Testing
@testable import TaboretKit

@Suite struct WindowLayoutTests {
    // A second screen, left of the main one: negative and odd numbers.
    let screen = CGRect(x: -1727, y: 25, width: 1727, height: 1051)
    let window = CGRect(x: 0, y: 0, width: 800, height: 600)

    @Test(arguments: [0.0, 10.0]) func everythingStaysOnTheScreen(gap: Double) {
        for layout in WindowLayout.allCases {
            let frame = layout.frame(for: window, in: screen, gap: gap)
            #expect(screen.contains(frame), "\(layout)")
            #expect(frame.width > 0 && frame.height > 0)
        }
    }

    @Test func neighboursMeetExactly() {
        func f(_ l: WindowLayout, _ gap: CGFloat = 0) -> CGRect { l.frame(for: window, in: screen, gap: gap) }
        #expect(f(.leftHalf).maxX == f(.rightHalf).minX)
        #expect(f(.leftThird).maxX == f(.centreThird).minX && f(.centreThird).maxX == f(.rightThird).minX)
        #expect(f(.maximise) == screen)
        #expect(f(.rightHalf, 10).minX - f(.leftHalf, 10).maxX == 10)
        #expect(f(.leftHalf, 10).minX - screen.minX == 10)
    }

    @Test func centreKeepsTheSizeUnlessTooBig() {
        #expect(WindowLayout.centre.frame(for: window, in: screen).size == window.size)
        let huge = CGRect(x: 0, y: 0, width: 5000, height: 5000)
        #expect(WindowLayout.centre.frame(for: huge, in: screen).size == screen.size)
    }

    @Test func snapsAtTheEdgesOnly() {
        func at(_ x: CGFloat, _ y: CGFloat) -> WindowLayout? { .snap(at: CGPoint(x: screen.minX + x, y: screen.minY + y), in: screen) }
        #expect(at(0, 500) == .leftHalf)
        #expect(at(1726, 500) == .rightHalf)
        #expect(at(800, 0) == .maximise)
        #expect(at(0, 10) == .topLeft && at(20, 0) == .topLeft)
        #expect(at(1726, 1040) == .bottomRight)
        #expect(at(800, 500) == nil && at(800, 1050) == nil)
        #expect(at(-50, 500) == nil)
    }
}
