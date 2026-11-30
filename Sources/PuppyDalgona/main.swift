import AppKit
import ServiceManagement
import SpriteKit

/// 클릭해도 앞에 있던 앱의 포커스를 뺏지 않는 투명 패널
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class OverlayView: SKView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 사용자가 가입해 만든 외부 링크. 비어 있으면 메뉴에 나오지 않는다.
/// 앱이 직접 접속하지 않고 브라우저로 연다.
private enum Links {
    static let support = ""    // Buy Me a Coffee
    static let customPet = ""  // 우리 강아지로 만들기 신청 폼
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var panel: OverlayPanel!
    private var scene: SnowScene!
    private var statusItem: NSStatusItem!
    private var mouseTimer: Timer?
    private var overlayView: SKView!
    // 눈 내리기·눈 적게 내리기·눈 멈추기는 셋 중 하나만 고른다
    private let snowItem = NSMenuItem(title: String(localized: "Let It Snow"), action: #selector(chooseSnow), keyEquivalent: "")
    private let lightItem = NSMenuItem(title: String(localized: "Light Snow"), action: #selector(chooseLightSnow), keyEquivalent: "")
    private let stopItem = NSMenuItem(title: String(localized: "Stop Snow"), action: #selector(stopSnow), keyEquivalent: "")
    private let idleItem = NSMenuItem(title: String(localized: "Only When I'm Idle"), action: #selector(toggleIdleSnow), keyEquivalent: "")
    private let treeItem = NSMenuItem(title: String(localized: "Christmas Tree"), action: #selector(toggleTree), keyEquivalent: "")
    private let snowmanItem = NSMenuItem(title: String(localized: "Snowman"), action: #selector(toggleSnowman), keyEquivalent: "")
    private let dogItem = NSMenuItem(title: String(localized: "Puppy"), action: #selector(toggleDog), keyEquivalent: "")
    private let breedItems = Breed.allCases.map { NSMenuItem(title: $0.title, action: #selector(chooseBreed(_:)), keyEquivalent: "") }
    private let demoItem = NSMenuItem(title: String(localized: "Demo Mode (for recording)"), action: #selector(toggleDemo), keyEquivalent: "")
    private let supportItem = NSMenuItem(title: String(localized: "Buy Dalgona a Treat (Support)"), action: #selector(openSupport), keyEquivalent: "")
    private let customPetItem = NSMenuItem(title: String(localized: "Request Your Own Dog"), action: #selector(openCustomPet), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: String(localized: "Launch at Login"), action: #selector(toggleLogin), keyEquivalent: "")
    private let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["showTree": true, "showSnowman": true, "showDog": true, "lightSnow": true, "idleSnow": true])
        let screen = NSScreen.screens[0]

        panel = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false

        let view = OverlayView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.allowsTransparency = true
        view.preferredFramesPerSecond = 30
        view.ignoresSiblingOrder = true
        overlayView = view
        let breed = Breed(rawValue: defaults.string(forKey: "breed") ?? "") ?? .golden
        scene = SnowScene(size: screen.frame.size, breed: breed)
        scene.scaleMode = .resizeFill
        scene.groundY = screen.visibleFrame.minY - screen.frame.minY
        scene.topY = screen.visibleFrame.maxY - screen.frame.minY
        scene.showTree = defaults.bool(forKey: "showTree")
        scene.showSnowman = defaults.bool(forKey: "showSnowman")
        scene.showDog = defaults.bool(forKey: "showDog")
        scene.lightSnow = defaults.bool(forKey: "lightSnow")
        scene.snowOnlyWhenIdle = defaults.bool(forKey: "idleSnow")
        view.presentScene(scene)
        panel.contentView = view
        panel.orderFrontRegardless()

        setUpMenu()

        // 마우스가 움직일 때만 클릭 통과 여부를 다시 정한다.
        // 강아지가 커서 밑으로 지나가는 경우는 느린 타이머가 메운다.
        let mouseEvents: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        NSEvent.addGlobalMonitorForEvents(matching: mouseEvents) { [weak self] _ in self?.updateClickThrough() }
        NSEvent.addLocalMonitorForEvents(matching: mouseEvents) { [weak self] event in
            self?.updateClickThrough()
            return event
        }
        NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in self?.scene.windowsMayMove() }
        panel.acceptsMouseMovedEvents = true
        mouseTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.updateClickThrough()
        }
        mouseTimer?.tolerance = 0.1
        // 화면이 꺼지거나 잠기면 그리기를 멈춘다
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.overlayView.isPaused = true }
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.overlayView.isPaused = false }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
    }

    private func updateClickThrough() {
        let mouse = NSEvent.mouseLocation
        let point = CGPoint(x: mouse.x - panel.frame.minX, y: mouse.y - panel.frame.minY)
        let wants = scene.wantsMouse(at: point)
        if panel.ignoresMouseEvents == wants { panel.ignoresMouseEvents = !wants }
    }

    @objc private func screensChanged() {
        let screen = NSScreen.screens[0]
        panel.setFrame(screen.frame, display: true)
        scene.size = screen.frame.size
        scene.groundY = screen.visibleFrame.minY - screen.frame.minY
        scene.topY = screen.visibleFrame.maxY - screen.frame.minY
        scene.relayout()
    }

    // MARK: Menu bar

    private func setUpMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let icon = NSImage(contentsOf: Bundle.main.url(forResource: "menubar", withExtension: "png")!)!
        // 노치가 있는 맥은 메뉴바가 38pt, 없는 맥은 24pt라 메뉴바 높이에 비례해 키운다
        let screen = NSScreen.screens[0]
        let barHeight = screen.frame.maxY - screen.visibleFrame.maxY
        let height = max(18, (barHeight * 0.72).rounded())
        icon.size = NSSize(width: (icon.size.width * height / icon.size.height).rounded(), height: height)
        icon.isTemplate = true
        icon.accessibilityDescription = "Puppy Dalgona"
        statusItem.button?.image = icon
        // 메뉴바가 낮은 모니터에서는 잘리지 않게 버튼 높이에 맞춰 줄인다
        statusItem.button?.imageScaling = .scaleProportionallyDown
        let menu = NSMenu()
        menu.delegate = self
        // 견종·쉴 때만 내리기 항목을 직접 켜고 끈다
        menu.autoenablesItems = false
        let quitItem = NSMenuItem(title: String(localized: "Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for (item, breed) in zip(breedItems, Breed.allCases) {
            item.representedObject = breed.rawValue
            item.indentationLevel = 1
        }
        for item in [snowItem, lightItem, stopItem, idleItem, treeItem, snowmanItem, dogItem, loginItem, demoItem, supportItem, customPetItem] + breedItems { item.target = self }
        [snowItem, lightItem, stopItem, idleItem, .separator(), treeItem, snowmanItem, dogItem].forEach(menu.addItem)
        breedItems.forEach(menu.addItem)
        supportItem.isHidden = Links.support.isEmpty
        customPetItem.isHidden = Links.customPet.isEmpty
        [.separator(), customPetItem, supportItem, .separator(), loginItem, demoItem, .separator(), quitItem].forEach(menu.addItem)
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        snowItem.state = scene.isSnowing && !scene.lightSnow ? .on : .off
        lightItem.state = scene.isSnowing && scene.lightSnow ? .on : .off
        stopItem.state = scene.isSnowing ? .off : .on
        idleItem.state = scene.snowOnlyWhenIdle ? .on : .off
        idleItem.isEnabled = scene.isSnowing
        treeItem.state = scene.showTree ? .on : .off
        snowmanItem.state = scene.showSnowman ? .on : .off
        dogItem.state = scene.showDog ? .on : .off
        for item in breedItems {
            item.state = item.representedObject as? String == scene.breed.rawValue ? .on : .off
            item.isEnabled = scene.showDog
        }
        // 녹화할 때만 쓰는 항목이라 Option 키를 누른 채 열 때만 보인다
        demoItem.isHidden = !NSEvent.modifierFlags.contains(.option) && !scene.demoMode
        demoItem.state = scene.demoMode ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func chooseSnow() { setLightSnow(false) }
    @objc private func chooseLightSnow() { setLightSnow(true) }

    private func setLightSnow(_ light: Bool) {
        scene.lightSnow = light
        defaults.set(light, forKey: "lightSnow")
        scene.setSnowing(true)
    }

    /// 내리는 눈과 쌓인 눈을 한 번에 없앤다
    @objc private func stopSnow() {
        scene.setSnowing(false)
        scene.clearSnow()
    }

    @objc private func openSupport() { open(Links.support) }
    @objc private func openCustomPet() { open(Links.customPet) }

    private func open(_ link: String) {
        guard let url = URL(string: link) else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func toggleDemo() {
        scene.demoMode.toggle()
    }

    @objc private func toggleIdleSnow() {
        scene.snowOnlyWhenIdle.toggle()
        defaults.set(scene.snowOnlyWhenIdle, forKey: "idleSnow")
    }

    @objc private func toggleSnowman() {
        scene.showSnowman.toggle()
        defaults.set(scene.showSnowman, forKey: "showSnowman")
    }

    @objc private func toggleTree() {
        scene.showTree.toggle()
        defaults.set(scene.showTree, forKey: "showTree")
    }

    @objc private func toggleDog() {
        scene.showDog.toggle()
        defaults.set(scene.showDog, forKey: "showDog")
    }

    @objc private func chooseBreed(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let breed = Breed(rawValue: raw) else { return }
        scene.breed = breed
        defaults.set(raw, forKey: "breed")
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSSound.beep()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
