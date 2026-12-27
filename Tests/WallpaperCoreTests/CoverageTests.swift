import CoreGraphics
import Testing
@testable import WallpaperCore

@Suite struct CoverageTests {
    let screen = CGRect(x: 100, y: 50, width: 1440, height: 800)

    @Test func maximizedAndTiledWindowsCover() {
        #expect(Coverage.isCovered(screen, by: [screen]))
        let left = CGRect(x: 100, y: 50, width: 718, height: 800)
        let right = CGRect(x: 822, y: 50, width: 718, height: 800)
        #expect(Coverage.isCovered(screen, by: [left, right]))
    }

    @Test func partlyVisibleDesktopIsNotCovered() {
        #expect(!Coverage.isCovered(screen, by: []))
        #expect(!Coverage.isCovered(screen, by: [screen.insetBy(dx: 60, dy: 40)]))
        #expect(!Coverage.isCovered(screen, by: [screen.offsetBy(dx: 1440, dy: 0)]))
    }
}
