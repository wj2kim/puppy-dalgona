import SpriteKit

enum Breed: String, CaseIterable {
    case golden, dachshund, shiba

    var title: String {
        switch self {
        case .golden: String(localized: "Dalgona (Golden Retriever)")
        case .dachshund: String(localized: "Dachshund")
        case .shiba: String(localized: "Shiba Inu")
        }
    }
}

/// 그려 둔 동작 컷을 상황에 맞게 바꿔 보여 준다.
/// 물어 오기(알아챔 → 질주 → 점프해서 물기 → 물고 달리기 → 뿌듯)와
/// 눈 맞기(놀람 → 머리에 퍽 → 털기 → 눈 얹고 헤헤), 배 문지르기(알아챔 → 발라당 → 헤헤·꼼지락 → 하트),
/// 눈 파고들기(뛰어듦 → 파묻혀 꿈틀 → 눈 얹고 나와 털기)는
/// 컷을 순서대로 이어 붙인다.
final class Dog: SKSpriteNode {
    enum Event {
        case caught
        case dropped(CGPoint)
    }

    private enum Mode { case idle, walk, run, sniff, sleep, happy, chase, fetch, scripted, belly }

    var breed: Breed {
        didSet { pose = ""; setPose("sit") }
    }

    private static let gravity: CGFloat = 1100
    private var mode = Mode.idle
    private var timer: TimeInterval = 2
    private var targetX: CGFloat = 0
    private var returnX: CGFloat = 0
    private var hopY: CGFloat = 0
    private var vy: CGFloat = 0
    private var animTime: TimeInterval = 0
    private var pose = ""
    private var idlePose = "sit"
    private var lastRub: TimeInterval = 0
    private weak var toy: Frisbee?
    private var script: [(pose: String, time: TimeInterval)] = []
    private var onScriptEnd: (() -> Event?)?
    private let shadow = SKSpriteNode(texture: Art.shadow)

    /// 눈이 내리고 땅에 충분히 쌓였을 때만 눈에 파고든다
    var canDive = false
    private var isDiving: Bool { script.contains { $0.pose.hasPrefix("dive") } }
    private(set) var isCarrying = false
    /// 빠르게 움직여서 30fps가 필요한 동안
    var isFast: Bool { hopY > 0 || [.run, .chase, .fetch].contains(mode) }
    /// 걷기·동작 컷처럼 천천히 바뀌는 동안
    var isAnimating: Bool { [.walk, .scripted, .belly].contains(mode) }

    private var facing: CGFloat { xScale < 0 ? -1 : 1 }
    init(breed: Breed) {
        self.breed = breed
        let texture = Art.texture("\(breed.rawValue)-sit")
        super.init(texture: texture, color: .clear, size: Art.pointSize(texture))
        anchorPoint = CGPoint(x: 0.5, y: 0)
        shadow.zPosition = -1
        addChild(shadow)
        setPose("sit")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func chase(_ toy: Frisbee, returnTo x: CGFloat) {
        guard !isCarrying, mode != .scripted else { return }
        self.toy = toy
        returnX = x
        play([("notice", 0.3)]) { [weak self] in
            self?.mode = .chase
            return nil
        }
    }

    /// 녹화용 데모: 잠들지 않는다
    var stayAwake = false

    private var isBusy: Bool { isCarrying || [.chase, .fetch, .scripted, .belly].contains(mode) }

    /// 클릭하면 제자리에서 혀 내밀고 헤헤 한다. 자고 있었으면 깬다.
    /// 두 번 누르면 쌓인 눈에 파고든다. 헤헤 하던 중이어도 바로 뛰어든다.
    func dive() {
        guard canDive, !isCarrying, !isDiving, ![.chase, .fetch, .belly].contains(mode) else { return }
        toy = nil
        playDive()
    }

    func poke() {
        guard !isBusy else { return }
        play([("happy", 1.4)]) { nil }
    }

    /// 눈사람이 무너지는 걸 보면 좋아한다
    func cheer() {
        guard !isBusy, hopY == 0 else { return }
        play([("happy", 1.4)]) { nil }
    }

    /// 눈덩이에 맞으면 반응한다. 물고 있거나 이미 반응 중이면 무시한다.
    func hitBySnow() -> Bool {
        guard !isCarrying, !isDiving, !script.contains(where: { $0.pose.hasPrefix("snow") }) else { return false }
        toy = nil
        play([("snowsurprise", 0.15), ("snowhit", 0.5), ("snowshake", 0.7), ("snowhappy", 1.6)]) { nil }
        return true
    }

    /// 누른 채 좌우로 문지를 때마다 불린다. 처음이면 발라당 눕고, 누운 동안은 계속 좋아한다.
    func rub() {
        lastRub = animTime
        guard mode != .belly, !script.contains(where: { $0.pose.hasPrefix("pet") }) else { return }
        guard !isCarrying, !isDiving, mode != .chase, mode != .fetch else { return }
        toy = nil
        play([("pet0", 0.25), ("pet1", 0.3)]) { [weak self] in
            self?.mode = .belly
            return nil
        }
    }

    func update(_ dt: TimeInterval, groundTop: CGFloat, minX: CGFloat, maxX: CGFloat) -> Event? {
        var event: Event?
        var speed: CGFloat = 0

        switch mode {
        case .belly:
            // 문지르기를 멈추고 잠시 지나면 하트를 띄우고 일어난다
            if animTime - lastRub > 0.7 {
                play([("pet4", 1.6)]) { nil }
            }
        case .idle, .sniff, .happy, .sleep:
            timer -= dt
            if timer <= 0 { pickNext(minX: minX, maxX: maxX) }
        case .walk, .run:
            speed = mode == .walk ? 50 : 170
            if move(toward: targetX, speed: speed, dt: dt) { rest(.random(in: 1.5...4)) }
        case .scripted:
            script[0].time -= dt
            if script[0].time <= 0 {
                script.removeFirst()
                if script.isEmpty {
                    let end = onScriptEnd
                    onScriptEnd = nil
                    rest(1.5)
                    event = end?()
                }
            }
        case .chase:
            guard let toy, toy.parent != nil, !toy.isHidden, toy.state != .held else { rest(1); break }
            speed = 240
            // 컷마다 코끝이 조금씩 달라서, 목표 지점은 첫 질주 컷의 코끝으로 고정해 계산한다
            let reach = Art.mouth("\(breed.rawValue)-dash1") ?? CGPoint(x: size.width * 0.42, y: size.height * 0.55)
            let side: CGFloat = toy.position.x >= position.x ? 1 : -1
            move(toward: toy.position.x - reach.x * side, speed: speed, dt: dt)
            let mouthX = position.x + reach.x * facing
            let height = toy.position.y - groundTop
            let mouthHeight = reach.y + hopY
            // 가까이 내려오는 프리스비는 뛰어올라 낚아챈다
            if toy.state == .flying, toy.velocity.dy < 0, hopY == 0,
               abs(toy.position.x - mouthX) < 60, height > reach.y + 10, height < 160 {
                hop(sqrt(2 * Self.gravity * (height - reach.y)))
            }
            let caught: Bool
            if toy.state == .flying {
                caught = hypot(toy.position.x - mouthX, height - mouthHeight) < 30
            } else {
                // 바닥에 있으면 가로 거리만 본다. 몸에 닿을 만큼 가까워도 줍는다.
                caught = abs(toy.position.x - mouthX) < 30 || abs(toy.position.x - position.x) < reach.x
            }
            if caught {
                self.toy = nil
                isCarrying = true
                event = .caught
                mode = .fetch
                // 바닥에서 주울 때도 살짝 뛰어올라 무는 컷을 보여 준다
                if toy.state != .flying { hop(170) }
            }
        case .fetch:
            speed = 160
            if move(toward: returnX, speed: speed, dt: dt) {
                play([("proud", 1.8)]) { [weak self] in
                    guard let self else { return nil }
                    isCarrying = false
                    play([("happy", 1.2)]) { nil }
                    let offset = Art.disc("\(breed.rawValue)-proud") ?? CGPoint(x: size.width * 0.3, y: 6)
                    return .dropped(CGPoint(x: position.x + offset.x * facing, y: position.y))
                }
            }
        }

        if hopY > 0 || vy > 0 {
            hopY += vy * CGFloat(dt)
            vy -= Self.gravity * CGFloat(dt)
            if hopY <= 0 { hopY = 0; vy = 0 }
        }
        // 물고 달릴 때는 컷이 한 장이라 위아래로 통통 튀어 달리는 느낌을 낸다
        let bob = mode == .fetch && hopY == 0 ? abs(sin(CGFloat(animTime) * 14)) * 3 : 0
        position.y = groundTop + hopY + bob
        shadow.position = CGPoint(x: 0, y: -hopY - bob + 1)
        shadow.alpha = max(0.3, 1 - hopY / 120)
        animate(dt, speed: speed)
        return event
    }

    private func play(_ frames: [(String, TimeInterval)], then end: @escaping () -> Event?) {
        mode = .scripted
        script = frames.map { (pose: $0.0, time: $0.1) }
        onScriptEnd = end
    }

    private func pickNext(minX: CGFloat, maxX: CGFloat) {
        switch Double.random(in: 0..<1) {
        case ..<0.35:
            mode = .walk
            targetX = .random(in: minX...maxX)
        case ..<0.5:
            mode = .run
            targetX = .random(in: minX...maxX)
        case ..<0.65:
            mode = .sniff
            timer = .random(in: 2...4)
        case ..<0.75 where !stayAwake:
            mode = .sleep
            timer = .random(in: 10...20)
        case ..<0.8:
            hop(.random(in: 200...300))
            rest(1.2)
        case ..<0.86:
            // 가끔 혼자 신나서 헤헤 한다
            play([("happy", 1.4)]) { nil }
        case ..<0.94:
            // 화면을 보며 꼬리를 흔드는 애교. 두 컷을 번갈아 보여 꼬리가 좌우로 흔들린다.
            let wags = Int.random(in: 16...24)
            play((0..<wags).map { ($0 % 2 == 0 ? "wag1" : "wag2", 0.18) }) { nil }
        case ..<0.98 where canDive:
            playDive()
        default:
            xScale = -xScale
            rest(.random(in: 2...5))
        }
    }

    /// 쌓인 눈에 뛰어들었다가 머리에 눈을 얹고 나와서 턴다. 파묻힌 동안 더미가 꿈틀거린다.
    private func playDive() {
        let wiggle = (0..<4).map { ($0 % 2 == 0 ? "dive5" : "dive4", 0.22) }
        play([("dive0", 0.6), ("dive1", 0.3), ("dive2", 0.2), ("dive3", 0.25), ("dive4", 0.7)] + wiggle
            + [("dive6", 0.5), ("dive7", 0.4), ("dive8", 0.35), ("dive9", 1.4), ("snowshake", 0.7)]) { nil }
    }

    private func rest(_ seconds: TimeInterval) {
        mode = .idle
        timer = seconds
        idlePose = Bool.random() ? "sit" : "rest"
    }

    @discardableResult
    private func move(toward x: CGFloat, speed: CGFloat, dt: TimeInterval) -> Bool {
        let dx = x - position.x
        if abs(dx) < 3 { return true }
        xScale = dx > 0 ? 1 : -1
        let step = speed * CGFloat(dt)
        position.x += max(-step, min(step, dx))
        return abs(x - position.x) < 3
    }

    private func hop(_ velocity: CGFloat) {
        guard hopY == 0 else { return }
        vy = min(velocity, 560)
        hopY = 0.01
    }

    private func animate(_ dt: TimeInterval, speed: CGFloat) {
        animTime += dt
        if mode == .belly {
            setPose("pet\(Int(animTime / 0.25) % 2 + 2)")
        } else if mode == .scripted, let current = script.first {
            setPose(current.pose)
        } else if isCarrying {
            setPose(hopY > 0 ? "leap" : "carry")
        } else if hopY > 0 {
            setPose(mode == .chase ? "leap" : "walk2")
        } else if speed > 100 {
            setPose("dash\(Int(animTime / 0.1) % 2 + 1)")
        } else if speed > 0 {
            setPose("walk\(Int(animTime / 0.15) % 4 + 1)")
        } else {
            switch mode {
            case .sniff: setPose("sniff")
            case .sleep: setPose("sleep")
            case .happy: setPose("happy")
            default: setPose(idlePose)
            }
        }
    }

    private func setPose(_ name: String) {
        guard name != pose else { return }
        pose = name
        Art.show("\(breed.rawValue)-\(name)", on: self)
        shadow.size = CGSize(width: size.width * 0.75, height: 9)
    }
}
