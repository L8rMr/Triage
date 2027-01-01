import re,os
p='iOS/Triage/Sources/RemoteScreen.swift'; s=open(p).read()
p='.github/workflows/try.yml'; s=open(p).read(); i=s.index('\n  iphone:'); j=s.index('\n  android:'); s=s[:i]+s[i:j].replace('runs-on: macos-26','runs-on: xcode-27')+s[j:]; open(p,'w').write(s)
p='.github/try/iphone.sh'; s=open(p).read()
s=s.replace('id=$(xcrun simctl create','duo=$(xcrun simctl list devicetypes | grep "iPhone Duo" | tail -n1 | sed -E "s/.*\\((com[^)]*)\\).*/\\1/"); [ -n "$duo" ] && dt=$duo; python3 .github/try/demo.py /tmp/demo.json; echo "SAW device $dt $rt" >> $L\nid=$(xcrun simctl create',1); open(p,'w').write(s)
# made-up pictures for the demo's files: tall ones, like a phone's videos, and a PC's paths
p='.github/try/iphone.sh'; L=open(p).read().split('\n'); k=next(i for i,l in enumerate(L) if l.startswith('id=$('))
L[k]="""read -r dt rt <<<"$(xcrun simctl list -j | python3 -c 'import json,sys; j=json.load(sys.stdin); r=[x for x in j["runtimes"] if x["isAvailable"] and x["platform"]=="iOS"]; a=[(d["identifier"],x["identifier"]) for x in r for d in x["supportedDeviceTypes"] if d["name"] in ("iPhone 17 Pro","iPhone 18 Pro")] or [(d["identifier"],x["identifier"]) for x in r for d in x["supportedDeviceTypes"] if d["productFamily"]=="iPhone"]; print(*a[-1])')"; echo "SAW device $dt $rt" >> $L
id=$(xcrun simctl create ux "$dt" "$rt" 2>>$L | tail -n1); echo "SAW id $id" >> $L; xcrun simctl boot "$id" 2>>$L; xcrun simctl bootstatus "$id" -b | tail -1 >> $L"""
open(p,'w').write('\n'.join(L))
p='iOS/Triage/Sources/Demo.swift'; s=open(p).read()
s=s.replace('        switch op {\n        case "vitals": return vitals()','''        if op == "thumb" { let r = UIGraphicsImageRenderer(size: CGSize(width: 45, height: 80)); let i = r.image { c in UIColor(hue: CGFloat(abs((a["path"] as? String ?? "").count * 37 % 100)) / 100, saturation: 0.7, brightness: 0.8, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 45, height: 80)); UIColor.white.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 10, y: 28, width: 24, height: 24)) }; return ["jpg": i.jpegData(compressionQuality: 0.8)!.base64EncodedString()] }
        switch op {
        case "vitals": return vitals()''',1)
s=s.replace('        case "filesroot": FilesScreen(path: nil)','        case "filesroot": FilesScreen(path: nil)\n        case "filespc": FolderScreen(path: "C:\\\\Users\\\\alex\\\\Downloads")',1); open(p,'w').write(s)
s=open(p).read(); s=s.replace('        switch path {\n        case home,','        let path = path.contains(":") ? "\\(home)/Downloads" : path\n        switch path {\n        case home,',1); open(p,'w').write(s)
os.makedirs('iOS/TriageUITests',exist_ok=True)
open('iOS/TriageUITests/Menus.swift','w').write('''import XCTest
final class Menus: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ui-\\\\(n).png")) }
    func testMenus() {
        let a = XCUIApplication(); a.launchArguments = ["-demo", "-shot", "filespc", "-demoFile", "/tmp/demo.json", "-theme.choice", "apple", "-theme.mode", "dark"]; a.launch(); sleep(6); shot("start"); print("SAW first:", a.buttons.allElementsBoundByIndex.prefix(30).map(\\\\.label), a.menuButtons.count, a.popUpButtons.count)
        func tap(_ n: String) { for q in [a.buttons, a.popUpButtons, a.menuItems, a.images, a.staticTexts] { let e = q.matching(NSPredicate(format: "label == %@", n)).firstMatch; if e.exists { e.tap(); return } }; print("SAW no", n) }
        tap("More"); sleep(1); shot("more"); tap("Sort By"); sleep(2); shot("sort"); print("SAW sort:", a.buttons.allElementsBoundByIndex.map(\\\\.label))
        if a.buttons["Size"].exists { a.buttons["Size"].firstMatch.tap() }; sleep(1); shot("sorted")
        tap("Filters"); sleep(1); shot("filters"); tap("Kind"); sleep(2); shot("kind"); print("SAW kind:", a.buttons.allElementsBoundByIndex.map(\\\\.label))
        func press(_ n: String) { let e = a.buttons.matching(NSPredicate(format: "label == %@", n)).firstMatch; if e.exists { e.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).tap() } else { print("SAW no", n) } }
        press("Videos"); sleep(3); shot("videos")
        a.launchArguments[2] = "filesroot"; a.launch(); sleep(8); shot("root"); tap("Downloads"); sleep(3); shot("pushed"); tap("Back"); sleep(2); tap("Filters"); sleep(1); tap("Changed"); sleep(1); press("This week"); sleep(3); shot("rootweek")
        for t in ["classic", "win11", "win95", "braun"] { a.launchArguments[6] = t; a.launch(); sleep(9); shot("root-" + t); tap("Downloads"); sleep(3); shot("pushed-" + t) }
    }
}
'''.replace('\\\\','\\'))
p='iOS/project.yml'; s=open(p).read()
s=s.replace('  TriageWidgets:\n    type: app-extension','''  TriageUITests:
    type: bundle.ui-testing
    platform: iOS
    sources:
      - path: TriageUITests
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.alenlvovich.triage.ios.uitests
        GENERATE_INFOPLIST_FILE: YES
    dependencies:
      - target: Triage
  TriageWidgets:
    type: app-extension''',1).replace('        - TriageTests\n','        - TriageTests\n        - TriageUITests\n',1); open(p,'w').write(s)
p='.github/try/iphone.sh'; s=open(p).read(); s=s.replace("""grep -E "error:|failed|Executed|TEST|Restarting|crash" """,'''grep -E "error:|failed|Executed|TEST|Restarting|crash|SAW" '''); open(p,'w').write(s)
