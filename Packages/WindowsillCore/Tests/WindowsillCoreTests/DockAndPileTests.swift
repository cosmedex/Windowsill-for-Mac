import Foundation
import Testing

@testable import WindowsillCore

@Suite("Dock geometry")
struct DockGeometryTests {
    // (width, height) of common displays in points.
    static let screens: [(Double, Double)] = [(1440, 900), (1512, 982), (1728, 1117), (2560, 1440), (3008, 1692)]

    @Test(arguments: DockGeometryTests.screens)
    func bottomDock(width: Double, height: Double) {
        let frame = Rect(x: 0, y: 0, width: width, height: height)
        let visible = Rect(x: 0, y: 70, width: width, height: height - 70 - 25)
        let placement = DockGeometry.placement(screenFrame: frame, visibleFrame: visible)
        #expect(placement.edge == .bottom)
        #expect(placement.thickness == 70)
        #expect(placement.rect.y == 0)
        #expect(placement.rect.height == 70)
        // Centred, and never wider than the screen.
        #expect(abs(placement.rect.minX - (width - placement.rect.maxX)) < 0.001)
        #expect(placement.rect.width <= width - 16)
        #expect(placement.rect.width > 140)
    }

    @Test(arguments: DockGeometryTests.screens)
    func leftDock(width: Double, height: Double) {
        let frame = Rect(x: 0, y: 0, width: width, height: height)
        let visible = Rect(x: 64, y: 0, width: width - 64, height: height - 25)
        let placement = DockGeometry.placement(screenFrame: frame, visibleFrame: visible)
        #expect(placement.edge == .left)
        #expect(placement.thickness == 64)
        #expect(placement.rect.x == 0)
        #expect(placement.rect.width == 64)
        #expect(placement.rect.height <= height - 16)
    }

    @Test(arguments: DockGeometryTests.screens)
    func rightDock(width: Double, height: Double) {
        let frame = Rect(x: 0, y: 0, width: width, height: height)
        let visible = Rect(x: 0, y: 0, width: width - 64, height: height - 25)
        let placement = DockGeometry.placement(screenFrame: frame, visibleFrame: visible)
        #expect(placement.edge == .right)
        #expect(placement.rect.maxX == width)
    }

    @Test(arguments: DockGeometryTests.screens)
    func autohideLeavesOnlyATriggerStrip(width: Double, height: Double) {
        let frame = Rect(x: 0, y: 0, width: width, height: height)
        let visible = Rect(x: 0, y: 4, width: width, height: height - 4 - 25)
        #expect(DockGeometry.placement(screenFrame: frame, visibleFrame: visible).edge == .hidden)
    }

    @Test func autohideHintWins() {
        let frame = Rect(x: 0, y: 0, width: 1512, height: 982)
        let visible = Rect(x: 0, y: 70, width: 1512, height: 887)
        let placement = DockGeometry.placement(
            screenFrame: frame, visibleFrame: visible, hints: DockHints(autohide: true))
        #expect(placement == .hidden)
    }

    @Test func secondaryDisplayWithoutDock() {
        // A display to the right of the main one, menu bar only.
        let frame = Rect(x: 1512, y: 0, width: 2560, height: 1440)
        let visible = Rect(x: 1512, y: 0, width: 2560, height: 1415)
        #expect(DockGeometry.placement(screenFrame: frame, visibleFrame: visible).edge == .hidden)
    }

    @Test func globalOffsetsDoNotMatter() {
        let frame = Rect(x: -1920, y: 300, width: 1920, height: 1080)
        let visible = Rect(x: -1920, y: 372, width: 1920, height: 983)
        let placement = DockGeometry.placement(screenFrame: frame, visibleFrame: visible)
        #expect(placement.edge == .bottom)
        #expect(placement.thickness == 72)
    }

    @Test func preferencesRefineLength() {
        let frame = Rect(x: 0, y: 0, width: 1512, height: 982)
        let visible = Rect(x: 0, y: 70, width: 1512, height: 887)
        let few = DockGeometry.placement(
            screenFrame: frame, visibleFrame: visible, hints: DockHints(tileSize: 48, itemCount: 5))
        let many = DockGeometry.placement(
            screenFrame: frame, visibleFrame: visible, hints: DockHints(tileSize: 48, itemCount: 20))
        #expect(few.rect.width < many.rect.width)
    }
}

@Suite("Snow pile")
struct HeightfieldTests {
    func bottomDock(width: Double = 1512) -> DockPlacement {
        DockGeometry.placement(
            screenFrame: Rect(x: 0, y: 0, width: width, height: 982),
            visibleFrame: Rect(x: 0, y: 70, width: width, height: 887))
    }

    func field(dock: DockPlacement, width: Float = 1512) -> Heightfield {
        var field = Heightfield(width: width)
        field.configure(dock: dock, screenWidth: width, maxVisibleHeight: 24)
        return field
    }

    @Test func tallestAndShelteredBehindTheDock() {
        let field = field(dock: bottomDock())
        let centre = field.count / 2
        #expect(field.capacity[centre] == 24)
        #expect(field.capacity[0] < field.capacity[centre])
        #expect(field.shelter[0] < field.shelter[centre])
        // Sits on top of the Dock, sloping to the screen edge.
        #expect(field.baseline[centre] == 70)
        #expect(field.baseline[0] == 0)
    }

    @Test func depositsGrowButNeverPastCapacity() {
        var field = field(dock: bottomDock())
        for _ in 0..<10_000 { field.deposit(atX: 756, amount: 1) }
        #expect(field.maxHeight <= 24.0001)
        #expect(field.maxHeight > 20)
    }

    @Test func pileTapersAwayFromTheDock() {
        var field = field(dock: bottomDock())
        var rng = SplitMix64(seed: 3)
        for _ in 0..<40_000 {
            field.deposit(atX: rng.nextFloat() * 1512, amount: 0.05)
            field.relax()
        }
        let middle = field.heights[field.count / 2]
        let edge = field.heights[2]
        #expect(middle > edge)
    }

    @Test func relaxingLimitsSlope() {
        var field = field(dock: bottomDock())
        for _ in 0..<500 { field.deposit(atX: 756, amount: 1) }
        for _ in 0..<400 { field.relax() }
        let maxStep = zip(field.heights, field.heights.dropFirst()).map { abs($0 - $1) }.max() ?? 0
        #expect(maxStep <= Heightfield.reposeSlope * field.columnWidth + 0.5)
    }

    @Test func meltsOverMinutesNotSeconds() {
        var field = field(dock: bottomDock())
        for _ in 0..<10_000 { field.deposit(atX: 756, amount: 1) }
        let start = field.maxHeight
        // A typical above-freezing melt rate.
        for _ in 0..<(60 * 10) { field.melt(dt: 0.1, pointsPerSecond: 0.03) }  // 60 s
        #expect(field.maxHeight > start * 0.5)
        for _ in 0..<(60 * 10 * 20) { field.melt(dt: 0.1, pointsPerSecond: 0.03) }  // 20 more minutes
        #expect(field.maxHeight == 0)
    }

    @Test func snowBanksAgainstTheDocksEnds() {
        let field = field(dock: bottomDock())
        let dock = bottomDock()
        let justOutside = Int((Float(dock.rect.maxX) + 8) / field.columnWidth)
        let farAway = field.count - 2
        // Beside the Dock the snow lies on the ground and can bank up high against it.
        #expect(field.baseline[justOutside] == 0)
        #expect(field.capacity[justOutside] > 50)
        #expect(field.capacity[farAway] < 24)
    }

    @Test func snowSlidesOffTheDocksEnds() {
        var field = field(dock: bottomDock())
        let dock = bottomDock()
        let lastInside = Int((Float(dock.rect.maxX) - 1) / field.columnWidth)
        for _ in 0..<200 { field.deposit(atX: Float(lastInside) * field.columnWidth, amount: 1) }
        for _ in 0..<200 { field.relax() }
        // The surface steps down no more than the angle of repose allows where snow remains.
        #expect(field.heights[lastInside + 1] > 0)
    }

    @Test func surfaceIncludesBaseline() {
        var field = field(dock: bottomDock())
        #expect(field.surface(atX: 756) == 70)
        field.deposit(atX: 756, amount: 5)
        #expect(field.surface(atX: 756) > 70)
    }

    @Test func sideDockBanksIntoTheCorner() {
        let left = DockGeometry.placement(
            screenFrame: Rect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: Rect(x: 64, y: 0, width: 1448, height: 957))
        let field = field(dock: left)
        #expect(field.capacity[1] > field.capacity[field.count - 2])
        #expect(field.baseline.allSatisfy { $0 == 0 })
    }

    @Test func hiddenDockGivesAnEvenLowDrift() {
        let field = field(dock: .hidden)
        #expect(field.baseline.allSatisfy { $0 == 0 })
        #expect(field.capacity.allSatisfy { $0 > 0 && $0 < 24 })
    }

    @Test func movingTheDockKeepsSnowThatFits() {
        var field = field(dock: bottomDock())
        for _ in 0..<2_000 { field.deposit(atX: 756, amount: 1) }
        let before = field.volume
        field.configure(dock: .hidden, screenWidth: 1512, maxVisibleHeight: 24)
        #expect(field.volume > 0)
        #expect(field.volume <= before)
    }

    @Test func restoreClampsToCapacity() {
        var field = field(dock: bottomDock())
        field.restore(heights: Array(repeating: 100, count: field.count))
        let limit = field.capacity.max() ?? 0
        #expect(field.maxHeight <= limit)
        #expect(zip(field.heights, field.capacity).allSatisfy { $0 <= $1 })
        field.restore(heights: [1, 2, 3])  // wrong size: ignored
        #expect(field.maxHeight <= limit)
    }
}

@Suite("Window caps layout")
struct WindowCapLayoutTests {
    @Test func frontWindowHidesPartOfTheTopEdgeBehindIt() {
        let back = WindowFrame(id: 1, minX: 100, minY: 200, maxX: 900, maxY: 800)
        let front = WindowFrame(id: 2, minX: 400, minY: 100, maxX: 600, maxY: 700)
        let caps = WindowCapLayout.caps(windows: [front, back], screenWidth: 1512, screenHeight: 982)
        // Front window: one cap. Back window: split into two around the front window.
        #expect(caps.count == 3)
        #expect(caps.contains { $0.minX == 100 && $0.maxX == 400 && $0.top == 200 })
        #expect(caps.contains { $0.minX == 600 && $0.maxX == 900 })
    }

    @Test func ignoresMenuBarAndNarrowSegments() {
        let underMenuBar = WindowFrame(id: 1, minX: 0, minY: 10, maxX: 800, maxY: 600)
        let narrow = WindowFrame(id: 2, minX: 0, minY: 300, maxX: 50, maxY: 600)
        #expect(WindowCapLayout.caps(windows: [underMenuBar, narrow], screenWidth: 1512, screenHeight: 982).isEmpty)
    }
}

@Suite("Demo drift")
struct DemoDriftTests {
    @Test func fillMakesASoftDriftWithinCapacity() {
        let dock = DockGeometry.placement(
            screenFrame: Rect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: Rect(x: 0, y: 70, width: 1512, height: 887))
        var field = Heightfield(width: 1512)
        field.configure(dock: dock, screenWidth: 1512, maxVisibleHeight: 22)
        field.fill(fraction: 0.85)
        #expect(zip(field.heights, field.capacity).allSatisfy { $0 <= $1 + 0.001 })
        #expect(field.maxHeight > 15)
        #expect(field.heights[field.count / 2] > field.heights[1])
    }
}
