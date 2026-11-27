import SpriteKit

/// 던지면 앞으로 나는 속도만큼 떠서 활공하는 프리스비
final class Frisbee: SKSpriteNode {
    enum State { case grounded, held, flying }

    var state = State.grounded {
        didSet {
            Art.show(state == .grounded ? "frisbee-ground" : "frisbee-flying", on: self)
            zRotation = 0
        }
    }
    var velocity = CGVector.zero

    init() {
        let texture = Art.texture("frisbee-ground")
        super.init(texture: texture, color: .clear, size: Art.pointSize(texture))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// 손 움직임보다 덜 민감하게 날린다
    func launch(_ hand: CGVector) {
        let speed = hypot(hand.dx, hand.dy)
        let scale = speed > 0 ? min(speed * 0.6, 1100) / speed : 0
        velocity = CGVector(dx: hand.dx * scale, dy: hand.dy * scale)
        state = .flying
    }

    func step(_ dt: CGFloat, floor: CGFloat, width: CGFloat) {
        guard state == .flying else { return }
        // 올라갈 때는 공기 저항으로 서서히 느려지고, 내려올 때만 앞으로 나는 속도만큼 떠서 활공한다
        if velocity.dy > 0 {
            velocity.dy -= (1100 + velocity.dy * 1.2) * dt
        } else {
            velocity.dy -= (1100 - min(abs(velocity.dx) * 0.9, 750)) * dt
        }
        velocity.dx *= 1 - 0.35 * dt
        position.x += velocity.dx * dt
        position.y += velocity.dy * dt
        zRotation = max(-0.4, min(0.4, velocity.dy / 1500))
        if position.x < 20 || position.x > width - 20 {
            velocity.dx = -velocity.dx * 0.5
            position.x = min(max(position.x, 20), width - 20)
        }
        if position.y <= floor + size.height / 2 {
            state = .grounded
            velocity = .zero
        }
    }
}

final class Snowball: SKSpriteNode {
    var velocity = CGVector.zero
    var isFlying = false

    init() {
        let texture = Art.texture("ball")
        super.init(texture: texture, color: .clear, size: Art.pointSize(texture))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func step(_ dt: CGFloat) {
        velocity.dy -= 1300 * dt
        position.x += velocity.dx * dt
        position.y += velocity.dy * dt
    }
}
