import SpriteKit

/// 트리 그림 위에 얹는 별·빨간 볼의 빛과 반짝이. 트리의 자식이라 흔들면 같이 흔들린다.
/// SKAction 대신 시각으로 모양을 정해서, 느린 fps로 그려도 박자가 어긋나지 않는다.
final class TreeLights: SKNode {
    private static let starColor = NSColor(srgbRed: 1, green: 0.83, blue: 0.25, alpha: 1)
    private static let ballColor = NSColor(srgbRed: 1, green: 0.13, blue: 0.1, alpha: 1)
    private static let swellTime: TimeInterval = 2.2
    private static let fadeTime: TimeInterval = 0.8
    private static let ballPeriod: TimeInterval = 1.5
    private static let sparkleCount = 7

    private let starHalo = SKSpriteNode(texture: Art.halo(starColor, core: 0.25))
    private let starGlint = SKSpriteNode(texture: Art.glint)
    private var balls: [(halo: SKSpriteNode, glint: SKSpriteNode)] = []
    private var sparkles: [(node: SKSpriteNode, beat: Int)] = []
    private let treeSize: CGSize
    private var litAt: TimeInterval?

    /// 켠 직후 빛이 부풀었다 가라앉는 동안은 부드럽게 그린다
    var isSwelling: Bool { litAt.map { ProcessInfo.processInfo.systemUptime - $0 < Self.swellTime } ?? false }

    init(treeSize: CGSize) {
        self.treeSize = treeSize
        super.init()
        isHidden = true

        let star = Art.light("star") ?? .zero
        for (node, z) in [(starHalo, -0.4), (starGlint, 0.4)] as [(SKSpriteNode, CGFloat)] {
            node.position = star
            node.zPosition = z
            addChild(node)
        }
        starGlint.position = CGPoint(x: star.x + 5, y: star.y + 6)

        var index = 0
        while let point = Art.light("ball\(index)") {
            let halo = SKSpriteNode(texture: Art.halo(Self.ballColor, core: 0.3))
            halo.position = point
            halo.zPosition = 0.1
            let glint = SKSpriteNode(texture: Art.glint)
            glint.position = CGPoint(x: point.x - 1.5, y: point.y + 2)
            glint.zPosition = 0.5
            addChild(halo)
            addChild(glint)
            balls.append((halo, glint))
            index += 1
        }
        for _ in 0..<Self.sparkleCount {
            let node = SKSpriteNode(texture: Art.glint)
            node.zPosition = 0.3
            addChild(node)
            sparkles.append((node, -1))
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setLit(_ on: Bool) {
        litAt = on ? ProcessInfo.processInfo.systemUptime : nil
        isHidden = !on
        alpha = 0
    }

    func update() {
        guard let litAt else { return }
        let time = ProcessInfo.processInfo.systemUptime - litAt
        // 서서히 켜지면서 부풀었다가 제 크기로 가라앉는다. 지수가 1보다 작아서 가라앉는 쪽이 더 길다.
        alpha = Self.wave(min(time, Self.fadeTime), period: Self.fadeTime * 2)
        let swell = Self.wave(pow(min(time / Self.swellTime, 1), 0.7), period: 1)

        let pulse = Self.wave(time, period: 2)
        place(starHalo, size: 74 + 14 * pulse + 70 * swell, alpha: 0.75 + 0.25 * pulse)
        place(starGlint, size: 10 + 12 * Self.wave(time, period: 1.5) + 16 * swell, alpha: 1)

        for (index, ball) in balls.enumerated() {
            let phase = Double(index) / Double(balls.count)
            let glow = Self.wave(time - phase * Self.ballPeriod, period: Self.ballPeriod)
            place(ball.halo, size: 24 + 16 * glow + 20 * swell, alpha: 0.5 + 0.5 * glow)
            place(ball.glint, size: 4 + 12 * glow + 8 * swell, alpha: 0.3 + 0.7 * glow)
        }

        for index in sparkles.indices {
            let beats = time / 1.2 + Double(index) / Double(Self.sparkleCount)
            let beat = Int(beats)
            if beat != sparkles[index].beat {
                sparkles[index].beat = beat
                sparkles[index].node.position = randomLeaf()
            }
            let shine = CGFloat(sin((beats - Double(beat)) * .pi))
            place(sparkles[index].node, size: 13 * shine + 6 * swell, alpha: shine)
        }
    }

    private func place(_ node: SKSpriteNode, size: CGFloat, alpha: CGFloat) {
        node.size = CGSize(width: size, height: size)
        node.alpha = alpha
    }

    /// 0~1을 오가는 물결
    private static func wave(_ time: TimeInterval, period: TimeInterval) -> CGFloat {
        CGFloat(0.5 - 0.5 * cos(time / period * 2 * .pi))
    }

    /// 아래로 갈수록 넓어지는 잎 부분의 아무 자리
    private func randomLeaf() -> CGPoint {
        let height = CGFloat.random(in: 0.27...0.75)
        let halfWidth = treeSize.width * 0.5 * (1 - height)
        return CGPoint(x: .random(in: -halfWidth...halfWidth), y: treeSize.height * height)
    }
}
