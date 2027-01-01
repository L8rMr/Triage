import XCTest
final class Menus: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ui-\(n).png")) }
    func testMenus() {
        let a = XCUIApplication(); a.launchArguments = ["-demo", "-shot", "filespc", "-demoFile", "/tmp/demo.json", "-theme.choice", "apple", "-theme.mode", "dark"]; a.launch(); sleep(6); shot("start"); print("SAW first:", a.buttons.allElementsBoundByIndex.prefix(30).map(\.label), a.menuButtons.count, a.popUpButtons.count)
        func tap(_ n: String) { for q in [a.buttons, a.popUpButtons, a.menuItems, a.images, a.staticTexts] { let e = q.matching(NSPredicate(format: "label == %@", n)).firstMatch; if e.exists { e.tap(); return } }; print("SAW no", n) }
        tap("More"); sleep(1); shot("more"); tap("Sort By"); sleep(2); shot("sort"); print("SAW sort:", a.buttons.allElementsBoundByIndex.map(\.label))
        if a.buttons["Size"].exists { a.buttons["Size"].firstMatch.tap() }; sleep(1); shot("sorted")
        tap("Filters"); sleep(1); shot("filters"); tap("Kind"); sleep(2); shot("kind"); print("SAW kind:", a.buttons.allElementsBoundByIndex.map(\.label))
        func press(_ n: String) { let e = a.buttons.matching(NSPredicate(format: "label == %@", n)).firstMatch; if e.exists { e.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).tap() } else { print("SAW no", n) } }
        press("Videos"); sleep(3); shot("videos")
        a.launchArguments[2] = "filesroot"; a.launch(); sleep(8); shot("root"); tap("Downloads"); sleep(3); shot("pushed"); tap("Back"); sleep(2); tap("Filters"); sleep(1); tap("Changed"); sleep(1); press("This week"); sleep(3); shot("rootweek")
        for t in ["classic", "win11", "win95", "braun"] { a.launchArguments[6] = t; a.launch(); sleep(9); shot("root-" + t); tap("Downloads"); sleep(3); shot("pushed-" + t) }
    }
}
