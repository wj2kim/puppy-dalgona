import AppKit
import SpriteKit

final class SnowScene: SKScene {
    var groundY: CGFloat = 0
    /// 메뉴바 바로 아래. 윗변이 여기 닿은 창(최대화·전체 화면)에는 눈을 얹지 않는다.
    var topY: CGFloat = .greatestFiniteMagnitude
    /// 메뉴에서 고른 상태. 실제로 내리는지는 isFalling이 정한다.
    private(set) var isSnowing = false
    /// 켜 두면 사용자가 잠시 손을 놓았을 때만 내리고, 다시 일하면 그친다
    var snowOnlyWhenIdle = true
    private var isFalling = false
    /// 메뉴에서 켜거나 앱을 처음 띄웠을 때는 손을 놓지 않아도 잠깐 보여 준다
    private var showUntil: TimeInterval = 0
    private var idleCheck: TimeInterval = 0
    /// 주 모니터(눈이 내리는 화면)에서 마지막으로 일한 시각
    private var lastWorkHere: TimeInterval = 0
    private var focusCheckedAt: TimeInterval = -.infinity
    private var focusOnMain = true
    /// 절전: 눈송이를 줄여 CPU를 덜 쓴다
    var lightSnow = false { didSet { emitter.particleBirthRate = isFalling ? birthRate : 0 } }
    private var birthRate: CGFloat { lightSnow ? 7 : 18 }
    var showTree = true { didSet { tree.isHidden = !showTree } }
    var showSnowman = true { didSet { snowman.isHidden = !showSnowman } }
    var showDog = true {
        didSet {
            dog.isHidden = !showDog
            frisbee.isHidden = !showDog || dog.isCarrying
        }
    }
    var breed: Breed {
        get { dog.breed }
        set { dog.breed = newValue }
    }

    private static let maxGroundDepth: CGFloat = 15
    private static let maxCapDepth: CGFloat = 10
    private static let shakeOffDepth: CGFloat = 6
    private static let snowmanRebuildDelay: TimeInterval = 6
    // 눈송이가 실제로 내리는 동안에만 쌓인다. 앱을 켤 때 이미 쌓여 있으므로 일하는 동안 안 쌓여도 비어 보이지 않는다.
    private static let groundFullSnowTime: CGFloat = 90
    private static let capFullSnowTime: CGFloat = 45
    private static let treeFullSnowTime: CGFloat = 150
    private static let idleBeforeSnow: TimeInterval = 30

    /// 녹화용 데모: 3초만 쉬어도 눈이 오고, 10배 빨리 쌓이고, 강아지가 화면 가운데에서 깨어 있다
    var demoMode = false { didSet { dog.stayAwake = demoMode } }
    private var idleBeforeSnow: TimeInterval { demoMode ? 3 : Self.idleBeforeSnow }
    private var snowSpeed: CGFloat { demoMode ? 10 : 1 }
    private static let previewTime: TimeInterval = 20

    private let emitter = SKEmitterNode()
    private let ground = SKNode()
    private let caps = SKNode()
    private let tree = Art.sprite("tree0-off")
    private var treeLit = false
    private var treeLight = "off"
    private let treeLights = TreeLights(treeSize: Art.pointSize(Art.texture("tree0-off")))
    /// 0~1. 눈이 내리는 동안 차오르고, 그림은 단계(0~4)별로 눈 덩어리가 늘어난다.
    private var treeSnow: CGFloat = 0
    private var treeStage: Int { Int(treeSnow * 4) }
    private var drawnTree = ""
    private let snowman = Art.sprite("snowman0")
    private var snowmanStage = 0
    private var snowmanRebuild: TimeInterval = 0
    private var isRebuilding = false
    private let dog: Dog
    private let frisbee = Frisbee()
    private var snowballs: [Snowball] = []

    private var groundDepth: CGFloat = 0
    private var drawnGroundDepth: CGFloat = -1
    private var capDepth: [Int: CGFloat] = [:]
    private var drawnCapsKey: [CGFloat] = []
    private var windows: [(id: Int, rect: CGRect)] = []
    private var scanCountdown: TimeInterval = 0
    /// 앱을 켰을 때 이미 눈이 소복이 쌓여 있게 한다. 창 위 눈은 첫 창 목록을 읽은 뒤 얹는다.
    private var startsCovered = true
    private var fastScanRemaining: TimeInterval = 0
    private var lastUpdate: TimeInterval?

    private var held: SKSpriteNode?
    /// 강아지를 누른 채 움직이는 중이면 마지막 위치와 방향, 좌우로 꺾은 횟수
    private var petting: (x: CGFloat, direction: CGFloat, strokes: Int)?
    private var dragSamples: [(point: CGPoint, time: TimeInterval)] = []

    private var standY: CGFloat { groundY + groundDepth * 0.4 }

    init(size: CGSize, breed: Breed) {
        dog = Dog(breed: breed)
        super.init(size: size)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didMove(to view: SKView) {
        backgroundColor = .clear

        caps.zPosition = 3
        ground.zPosition = 4
        addChild(caps)
        addChild(ground)

        emitter.particleTexture = Art.flake
        emitter.particleSize = CGSize(width: 10, height: 10)
        emitter.particleSpeed = 45
        emitter.particleSpeedRange = 30
        emitter.emissionAngle = -.pi / 2
        emitter.emissionAngleRange = 0.3
        emitter.xAcceleration = 3
        emitter.particleScale = 0.8
        emitter.particleScaleRange = 0.5
        emitter.particleAlpha = 0.95
        emitter.particleAlphaRange = 0.2
        emitter.particleBirthRate = 0
        emitter.zPosition = 5
        addChild(emitter)

        tree.zPosition = 6
        tree.isHidden = !showTree
        snowman.zPosition = 6
        snowman.isHidden = !showSnowman
        dog.zPosition = 8
        dog.isHidden = !showDog
        frisbee.zPosition = 9
        frisbee.isHidden = !showDog
        tree.addChild(treeLights)
        [tree, snowman, dog, frisbee].forEach(addChild)

        relayout()
        dog.position = CGPoint(x: size.width * 0.5, y: groundY)
        frisbee.position = CGPoint(x: size.width * 0.6, y: groundY)
        setSnowing(true)
        // 강아지가 눈에 파고들 수 있는 깊이(10pt)를 넘겨서 시작한다
        groundDepth = Self.maxGroundDepth * 0.7
        treeSnow = 0.5
    }

    func relayout() {
        emitter.position = CGPoint(x: size.width / 2, y: size.height + 8)
        emitter.particlePositionRange = CGVector(dx: size.width * 1.2, dy: 0)
        // 가장 느린 눈송이(약 30pt/s)가 화면을 다 내려올 만큼만 살린다
        emitter.particleLifetime = size.height / 28
        drawnGroundDepth = -1
        drawnCapsKey = []
    }

    // MARK: Snow control

    func setSnowing(_ on: Bool) {
        isSnowing = on
        showUntil = on ? ProcessInfo.processInfo.systemUptime + Self.previewTime : 0
        if on, !isFalling {
            startFalling()
        } else if !on, isFalling {
            stopFalling()
        }
    }

    /// 위에서부터 내려오길 기다리면 화면 아래까지 30초가 걸려서 안 내리는 것처럼 보인다.
    /// 화면 전체에 눈이 차 있는 상태로 시간을 앞당기고, 2초 동안 서서히 드러낸다.
    private func startFalling() {
        isFalling = true
        emitter.removeAction(forKey: "fade")
        emitter.resetSimulation()
        emitter.particleBirthRate = birthRate
        emitter.advanceSimulationTime(TimeInterval(emitter.particleLifetime) * 0.6)
        emitter.alpha = 0
        emitter.run(.fadeIn(withDuration: 2), withKey: "fade")
    }

    /// 남은 눈송이가 다 내려올 때까지 기다리지 않고 살짝 흐려지며 그친다
    private func stopFalling() {
        isFalling = false
        emitter.particleBirthRate = 0
        emitter.run(.sequence([
            .fadeOut(withDuration: 1.5),
            .run { [weak self] in
                self?.emitter.resetSimulation()
                self?.emitter.alpha = 1
            },
        ]), withKey: "fade")
    }

    private func updateFalling() {
        let now = ProcessInfo.processInfo.systemUptime
        // 입력 권한 없이 마지막 입력 시각만 본다
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        if idle < 1, isWorkingOnMainScreen(now) { lastWorkHere = now - idle }
        let resting = !snowOnlyWhenIdle || now - lastWorkHere >= idleBeforeSnow || now < showUntil
        let want = isSnowing && resting
        if want != isFalling { want ? startFalling() : stopFalling() }
    }

    func clearSnow() {
        groundDepth = 0
        capDepth.removeAll()
        snowballs.forEach { $0.removeFromParent() }
        snowballs.removeAll()
        treeSnow = 0
        drawCaps()
    }

    private func drawTree() {
        let name = "tree\(treeStage)-\(treeLight)"
        guard name != drawnTree else { return }
        drawnTree = name
        Art.show(name, on: tree)
    }

    private func toggleTreeLights() {
        treeLit.toggle()
        treeLights.setLit(treeLit)
        removeAction(forKey: "twinkle")
        guard treeLit else {
            treeLight = "off"
            return
        }
        let twinkle = SKAction.sequence([
            .run { [weak self] in self?.treeLight = "on1" }, .wait(forDuration: 0.5),
            .run { [weak self] in self?.treeLight = "on2" }, .wait(forDuration: 0.5),
        ])
        run(.repeatForever(twinkle), withKey: "twinkle")
    }

    /// 한 번 누르면 조명, 두 번 누르면 흔들어 쌓인 눈을 턴다.
    /// 한 번 누름은 두 번째 누름을 잠깐 기다렸다가 처리하고, 그 사이 두 번째가 늦게 오면 켠 조명을 되돌린다.
    private func clickTree(_ count: Int) {
        guard count >= 2 else {
            run(.sequence([.wait(forDuration: 0.25), .run { [weak self] in self?.toggleTreeLights() }]), withKey: "treeClick")
            return
        }
        if action(forKey: "treeClick") != nil { removeAction(forKey: "treeClick") } else { toggleTreeLights() }
        shakeTree()
    }

    private func shakeTree() {
        let swing = [0.06, -0.06, 0.045, -0.045, 0.02, 0].map { SKAction.rotate(toAngle: $0, duration: 0.07) }
        tree.run(.sequence(swing), withKey: "shake")
        guard treeStage > 0 else { return }
        let box = tree.frame
        dropCrumbs(count: 6 + treeStage * 3, x: box.minX + 10...box.maxX - 10, y: box.minY + box.height * 0.25...box.maxY - 20)
        treeSnow = 0
    }

    /// 눈은 주 모니터에만 내린다. 커서와 입력 중인 창이 둘 다 다른 모니터에 있으면 주 모니터는 쉬는 중으로 본다.
    private func isWorkingOnMainScreen(_ now: TimeInterval) -> Bool {
        guard let main = NSScreen.screens.first, NSScreen.screens.count > 1 else { return true }
        if main.frame.contains(NSEvent.mouseLocation) { return true }
        // 창 목록 읽기는 비싸서 2초에 한 번만 본다
        if now - focusCheckedAt >= 2 {
            focusCheckedAt = now
            focusOnMain = frontWindowIsOn(main)
        }
        return focusOnMain
    }

    private func frontWindowIsOn(_ screen: NSScreen) -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let info = list.first(where: { ($0[kCGWindowOwnerPID as String] as? Int32) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }),
              let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds)
        else { return false }
        // CG 좌표는 주 모니터 왼쪽 위가 원점이다
        return CGRect(origin: .zero, size: screen.frame.size).contains(CGPoint(x: rect.midX, y: rect.midY))
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        // 한가할 때는 초당 4번만 그리므로 그만큼의 시간은 그대로 흘려보낸다
        let dt = min(currentTime - (lastUpdate ?? currentTime), 0.3)
        lastUpdate = currentTime

        idleCheck -= dt
        if idleCheck <= 0 {
            idleCheck = 0.5
            updateFalling()
        }
        if isFalling {
            groundDepth = min(groundDepth + CGFloat(dt) * snowSpeed * Self.maxGroundDepth / Self.groundFullSnowTime, Self.maxGroundDepth)
            treeSnow = min(treeSnow + CGFloat(dt) * snowSpeed / Self.treeFullSnowTime, 1)
        }
        drawTree()
        treeLights.update()

        scanCountdown -= dt
        if scanCountdown <= 0 {
            // 창 목록 읽기가 이 앱에서 가장 비싼 일이라 드물게 본다. 끌어서 옮기는 동안은 fastScan이 매 프레임 챙긴다.
            // 눈이 내리면 1초, 그쳤어도 창에 쌓인 눈이 있으면 2초마다 보고, 둘 다 없으면 보지 않는다.
            scanCountdown = isFalling ? 1 : 2
            if isFalling || !capDepth.isEmpty { scanWindows() }
            if startsCovered {
                startsCovered = false
                for window in windows where !touchesTop(window.rect) { capDepth[window.id] = Self.maxCapDepth * 0.5 }
            }
            if isFalling {
                let step = Self.maxCapDepth / Self.capFullSnowTime * CGFloat(scanCountdown) * snowSpeed
                for window in windows where !touchesTop(window.rect) {
                    capDepth[window.id] = min((capDepth[window.id] ?? 0) + step, Self.maxCapDepth)
                }
            }
            drawCaps()
        }
        if fastScanRemaining > 0 {
            fastScanRemaining -= dt
            scanWindows()
            drawCaps()
        }
        if abs(groundDepth - drawnGroundDepth) >= 0.4 { drawGround() }

        snowman.position = CGPoint(x: 80, y: standY)
        tree.position = CGPoint(x: size.width - 80, y: standY)
        if snowmanStage == 4, !isRebuilding {
            snowmanRebuild -= dt
            if snowmanRebuild <= 0 { rebuildSnowman() }
        }

        frisbee.step(CGFloat(dt), floor: standY, width: size.width)
        if frisbee.state == .grounded { frisbee.position.y = standY + frisbee.size.height / 2 - 2 }
        updateSnowballs(CGFloat(dt))

        dog.canDive = isFalling && groundDepth >= 10
        let roam: ClosedRange<CGFloat> = demoMode ? size.width / 2 - 300...size.width / 2 + 300 : 150...size.width - 150
        if showDog, let event = dog.update(dt, groundTop: standY, minX: roam.lowerBound, maxX: roam.upperBound) {
            switch event {
            case .caught:
                frisbee.isHidden = true
                frisbee.state = .grounded
            case .dropped(let point):
                frisbee.isHidden = false
                frisbee.position.x = point.x
            }
        }

        // 달리기·던지기처럼 빠른 움직임은 30fps, 눈·걷기·동작 컷·짧은 효과는 20fps,
        // 트리 조명만 켜져 있으면 10fps, 아무것도 안 움직이면 4fps. 앉거나 자는 강아지는 4fps로 충분하다.
        let fast = held != nil || frisbee.state == .flying || !snowballs.isEmpty || (showDog && dog.isFast)
        let animating = isFalling || fastScanRemaining > 0 || (showDog && dog.isAnimating) || treeLights.isSwelling || children.contains { $0.hasActions() }
        let fps = fast ? 30 : animating ? 20 : showTree && treeLit ? 10 : 4
        if let view, view.preferredFramesPerSecond != fps { view.preferredFramesPerSecond = fps }
    }

    // MARK: Snowman

    private func updateSnowballs(_ dt: CGFloat) {
        let target = snowman.frame.insetBy(dx: snowman.size.width * 0.2, dy: 4)
        let dogTarget = dog.frame.insetBy(dx: dog.size.width * 0.15, dy: 4)
        // 세게 던지면 한 프레임에 70pt 넘게 날아 눈사람 판정 폭(약 45pt)을 건너뛴다. 8pt씩 나눠 검사한다.
        for ball in snowballs where ball.isFlying {
            let steps = max(1, Int((hypot(ball.velocity.dx, ball.velocity.dy) * dt / 8).rounded(.up)))
            for _ in 0..<steps {
                ball.step(dt / CGFloat(steps))
                if landed(ball, snowman: target, dog: dogTarget) {
                    ball.removeFromParent()
                    break
                }
            }
        }
        snowballs.removeAll { $0.parent == nil }
    }

    private func landed(_ ball: Snowball, snowman target: CGRect, dog dogTarget: CGRect) -> Bool {
        if showSnowman, snowmanStage < 4, !isRebuilding, target.contains(ball.position) {
            splat(at: ball.position)
            hitSnowman()
        } else if showDog, dogTarget.contains(ball.position), dog.hitBySnow() {
            splat(at: ball.position)
        } else if ball.position.y <= standY + 4 {
            splat(at: CGPoint(x: ball.position.x, y: standY + 4))
        } else {
            return ball.position.x < -50 || ball.position.x > size.width + 50
        }
        return true
    }

    private func splat(at point: CGPoint) {
        let puff = Art.sprite("splat1", anchor: CGPoint(x: 0.5, y: 0.5))
        puff.position = point
        puff.zPosition = 10
        addChild(puff)
        puff.run(.sequence([
            .wait(forDuration: 0.08), .run { Art.show("splat2", on: puff) },
            .wait(forDuration: 0.08), .run { Art.show("splat3", on: puff) },
            .wait(forDuration: 0.1), .fadeOut(withDuration: 0.25), .removeFromParent(),
        ]))
    }

    private func hitSnowman() {
        snowmanStage += 1
        Art.show("snowman\(snowmanStage)", on: snowman)
        snowman.run(.sequence([.moveBy(x: 3, y: 0, duration: 0.04), .moveBy(x: -6, y: 0, duration: 0.06), .moveBy(x: 3, y: 0, duration: 0.04)]))
        if snowmanStage == 4 {
            snowmanRebuild = Self.snowmanRebuildDelay
            if showDog { dog.cheer() }
        }
    }

    /// 복구하는 동안은 맞지 않는다. 단계와 그림은 사라진 순간에 함께 처음으로 되돌린다.
    private func rebuildSnowman() {
        guard !isRebuilding, snowmanStage > 0 else { return }
        isRebuilding = true
        snowman.removeAllActions()
        snowman.run(.sequence([
            .fadeOut(withDuration: 0.3),
            .run { [weak self] in
                guard let self else { return }
                snowmanStage = 0
                Art.show("snowman0", on: snowman)
            },
            .fadeIn(withDuration: 0.5),
            .run { [weak self] in self?.isRebuilding = false },
        ]))
    }

    // MARK: Window snow caps

    /// 마우스를 끄는 중에는 창이 옮겨질 수 있으니 잠깐 동안 매 프레임 창 위치를 본다
    func windowsMayMove() {
        fastScanRemaining = 0.3
    }

    private func scanWindows() {
        let previous = Dictionary(windows.map { ($0.id, $0.rect) }, uniquingKeysWith: { first, _ in first })
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        let screenHeight = NSScreen.screens.first?.frame.height ?? size.height
        windows = list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerPID as String] as? Int32) != me,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                  let id = info[kCGWindowNumber as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bounds),
                  r.width > 80, r.height > 50
            else { return nil }
            // CG 좌표는 위가 0, 장면 좌표는 아래가 0
            return (id, CGRect(x: r.minX, y: screenHeight - r.maxY, width: r.width, height: r.height))
        }
        // 옮겨지거나 크기가 바뀐 창의 눈은 따라가지 않고 털려 떨어진다
        for window in windows {
            guard let depth = capDepth[window.id], depth >= 1, let old = previous[window.id] else { continue }
            let moved = abs(old.minX - window.rect.minX) > 1 || abs(old.maxY - window.rect.maxY) > 1 || abs(old.width - window.rect.width) > 1
            guard moved else { continue }
            capDepth[window.id] = nil
            if touchesTop(old) { continue }
            // 살짝 덮인 정도면 조용히 사라지고, 충분히 쌓였을 때만 털려 떨어진다
            if depth >= Self.shakeOffDepth { shakeOff(from: old, depth: depth) }
        }
    }

    /// 윗변이 메뉴바에 닿은 창(최대화·전체 화면)에는 눈이 쌓이지 않는다
    private func touchesTop(_ rect: CGRect) -> Bool {
        rect.maxY >= topY - 4
    }

    private func shakeOff(from rect: CGRect, depth: CGFloat) {
        // 털리기 시작하는 깊이에서 0, 가득 쌓이면 1
        let fullness = (depth - Self.shakeOffDepth) / (Self.maxCapDepth - Self.shakeOffDepth)
        let spacing = 100 - 70 * fullness
        let count = min(40, max(3, Int(rect.width / spacing)))
        dropCrumbs(count: count, x: rect.minX + 6...rect.maxX - 6, y: rect.maxY...rect.maxY + depth, scale: 0.4...0.7 + 0.3 * fullness)
    }

    private func dropCrumbs(count: Int, x: ClosedRange<CGFloat>, y: ClosedRange<CGFloat>, scale: ClosedRange<CGFloat> = 0.4...0.7) {
        for _ in 0..<count {
            let crumb = Art.sprite("ball", anchor: CGPoint(x: 0.5, y: 0.5))
            crumb.setScale(.random(in: scale))
            crumb.position = CGPoint(x: .random(in: x), y: .random(in: y))
            let fall = max(crumb.position.y - groundY, 20)
            crumb.zPosition = 9
            addChild(crumb)
            let drop = SKAction.moveBy(x: .random(in: -24...24), y: -fall, duration: Double(sqrt(fall)) / 14 * .random(in: 0.85...1.15))
            drop.timingMode = .easeIn
            crumb.run(.sequence([drop, .fadeOut(withDuration: 0.4), .removeFromParent()]))
        }
    }

    private func drawCaps() {
        // 창 위치나 눈 높이가 그대로면 다시 굽지 않는다
        let key = windows.flatMap { [CGFloat($0.id), $0.rect.minX, $0.rect.maxY, $0.rect.width, ((capDepth[$0.id] ?? 0) * 2).rounded()] }
        guard key != drawnCapsKey else { return }
        drawnCapsKey = key
        caps.removeAllChildren()
        var alive = Set<Int>()
        // 목록은 앞 창부터 온다. 앞 창에 가려진 윗변 구간에는 눈을 얹지 않는다.
        for (index, window) in windows.enumerated() {
            alive.insert(window.id)
            guard let depth = capDepth[window.id], depth >= 1 else { continue }
            let top = window.rect.maxY
            var segments = [(window.rect.minX + 2, window.rect.maxX - 2)]
            for front in windows[..<index] where front.rect.minY < top + depth && front.rect.maxY > top - 1 {
                segments = segments.flatMap { subtract($0, front.rect.minX, front.rect.maxX) }
            }
            for (x0, x1) in segments where x1 - x0 > 10 {
                let path = CGMutablePath()
                addCap(to: path, x0: x0, x1: x1, y: top, depth: depth, seed: window.id)
                caps.addChild(Art.bake(path))
            }
        }
        capDepth = capDepth.filter { alive.contains($0.key) }
    }

    private func subtract(_ s: (CGFloat, CGFloat), _ a: CGFloat, _ b: CGFloat) -> [(CGFloat, CGFloat)] {
        if b <= s.0 || a >= s.1 { return [s] }
        var out: [(CGFloat, CGFloat)] = []
        if a > s.0 { out.append((s.0, a)) }
        if b < s.1 { out.append((b, s.1)) }
        return out
    }

    private func addCap(to path: CGMutablePath, x0: CGFloat, x1: CGFloat, y: CGFloat, depth: CGFloat, seed: Int) {
        path.move(to: CGPoint(x: x0, y: y - 1))
        path.addQuadCurve(to: CGPoint(x: x0 + 4, y: y + depth * 0.8), control: CGPoint(x: x0 - 1, y: y + depth * 0.6))
        var x = x0 + 4
        while x < x1 - 4 {
            let next = min(x + 10, x1 - 4)
            let h = depth * (0.8 + 0.2 * sin(next * 0.23 + CGFloat(seed)))
            path.addQuadCurve(to: CGPoint(x: next, y: y + h), control: CGPoint(x: (x + next) / 2, y: y + h + 1.5))
            x = next
        }
        path.addQuadCurve(to: CGPoint(x: x1, y: y - 1), control: CGPoint(x: x1 + 1, y: y + depth * 0.6))
        path.closeSubpath()
    }

    private func drawGround() {
        drawnGroundDepth = groundDepth
        ground.removeAllChildren()
        guard groundDepth >= 0.5 else { return }
        let top = groundY + groundDepth
        let wave = min(groundDepth, 4)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -5, y: groundY - 5))
        path.addLine(to: CGPoint(x: -5, y: top))
        var x: CGFloat = -5
        while x < size.width + 5 {
            let next = x + 14
            let h = top + wave * (0.5 * sin(next * 0.031) + 0.3 * sin(next * 0.11))
            path.addQuadCurve(to: CGPoint(x: next, y: h), control: CGPoint(x: x + 7, y: h + 1))
            x = next
        }
        path.addLine(to: CGPoint(x: x, y: groundY - 5))
        path.closeSubpath()
        ground.addChild(Art.bake(path))
    }

    // MARK: Mouse

    private func isGroundSnow(_ point: CGPoint) -> Bool {
        groundDepth >= 4 && point.y >= groundY && point.y <= groundY + groundDepth + 2
    }

    private func touchesFrisbee(_ point: CGPoint) -> Bool {
        showDog && !frisbee.isHidden && frisbee.frame.insetBy(dx: -8, dy: -8).contains(point)
    }

    /// 이 위치에서 클릭을 받아야 하면 true. 나머지 영역은 클릭이 아래 창으로 통과한다.
    func wantsMouse(at point: CGPoint) -> Bool {
        if held != nil || petting != nil { return true }
        if showTree, tree.frame.contains(point) { return true }
        if showSnowman, snowmanStage > 0, snowman.frame.contains(point) { return true }
        if showDog, dog.frame.contains(point) { return true }
        return touchesFrisbee(point) || isGroundSnow(point)
    }

    override func mouseDown(with event: NSEvent) {
        let point = event.location(in: self)
        if touchesFrisbee(point) {
            frisbee.state = .held
            grab(frisbee, at: point, time: event.timestamp)
        } else if showTree, tree.frame.contains(point) {
            clickTree(event.clickCount)
        } else if showSnowman, snowman.frame.contains(point) {
            // 멀쩡한 눈사람 발치를 누르면 거기서 눈덩이가 생겨 바로 맞은 것처럼 됐다. 눈사람 위에서는 눈을 뭉치지 않는다.
            if snowmanStage > 0 { rebuildSnowman() }
        } else if showDog, dog.frame.contains(point) {
            if event.clickCount >= 2 { dog.dive() } else { petting = (point.x, 0, 0) }
        } else if isGroundSnow(point) {
            groundDepth = max(groundDepth - 0.3, 0)
            let ball = Snowball()
            ball.zPosition = 9
            addChild(ball)
            snowballs.append(ball)
            grab(ball, at: point, time: event.timestamp)
        }
    }

    private func grab(_ node: SKSpriteNode, at point: CGPoint, time: TimeInterval) {
        held = node
        node.position = point
        dragSamples = [(point, time)]
    }

    override func mouseDragged(with event: NSEvent) {
        if var pet = petting {
            let x = event.location(in: self).x
            let dx = x - pet.x
            guard abs(dx) > 6 else { return }
            let direction: CGFloat = dx > 0 ? 1 : -1
            if direction != pet.direction { pet.strokes += 1 }
            pet.x = x
            pet.direction = direction
            petting = pet
            // 좌우로 두 번 이상 꺾으면 문지르는 것으로 본다
            if pet.strokes >= 2 { dog.rub() }
            return
        }
        guard let held else { return }
        let point = event.location(in: self)
        held.position = point
        dragSamples.append((point, event.timestamp))
        if dragSamples.count > 8 { dragSamples.removeFirst() }
    }

    override func mouseUp(with event: NSEvent) {
        if let pet = petting {
            petting = nil
            if pet.strokes < 2 { dog.poke() }
            return
        }
        guard let node = held else { return }
        held = nil
        let point = event.location(in: self)
        var velocity = CGVector.zero
        if let old = dragSamples.first(where: { event.timestamp - $0.time < 0.1 }), event.timestamp - old.time > 0.005 {
            let dt = CGFloat(event.timestamp - old.time)
            velocity = CGVector(dx: (point.x - old.point.x) / dt, dy: (point.y - old.point.y) / dt)
            let speed = hypot(velocity.dx, velocity.dy)
            if speed > 2200 { velocity = CGVector(dx: velocity.dx / speed * 2200, dy: velocity.dy / speed * 2200) }
        }
        if node === frisbee {
            frisbee.launch(velocity)
            if showDog { dog.chase(frisbee, returnTo: min(max(point.x, 150), size.width - 150)) }
        } else if let ball = node as? Snowball {
            ball.isFlying = true
            ball.velocity = velocity
        }
    }
}
