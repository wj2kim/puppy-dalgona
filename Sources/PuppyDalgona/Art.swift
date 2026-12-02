import AppKit
import SpriteKit

/// 그림 파일 불러오기와, 코드로 굽는 도형(쌓인 눈, 눈송이, 그림자)
enum Art {
    static let ink = NSColor(srgbRed: 0.25, green: 0.18, blue: 0.14, alpha: 1)
    static let snow = NSColor(srgbRed: 0.97, green: 0.94, blue: 0.88, alpha: 1)
    private static let line: CGFloat = 1.8
    private static var cache: [String: SKTexture] = [:]

    static func texture(_ name: String) -> SKTexture {
        if let cached = cache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { fatalError("그림 파일이 없다: \(name).png") }
        let texture = SKTexture(cgImage: cgImage)
        cache[name] = texture
        return texture
    }

    /// 그림은 레티나 2배 크기로 저장돼 있다
    static func pointSize(_ texture: SKTexture) -> CGSize {
        CGSize(width: texture.size().width / 2, height: texture.size().height / 2)
    }

    static func sprite(_ name: String, anchor: CGPoint = CGPoint(x: 0.5, y: 0)) -> SKSpriteNode {
        let texture = texture(name)
        let node = SKSpriteNode(texture: texture, size: pointSize(texture))
        node.anchorPoint = anchor
        return node
    }

    /// 그림 속 기준점(포인트, 발밑 가운데 기준). scripts/slice_art.py가 그림에서 찾아 둔다.
    /// mouths: 걷기 컷의 코끝, discs: 내려놓기 컷에 그려진 프리스비 가운데, lights: 트리의 별과 빨간 볼 가운데
    private static func points(_ file: String) -> [String: [CGFloat]] {
        guard let url = Bundle.main.url(forResource: file, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode([String: [CGFloat]].self, from: data)
        else { return [:] }
        return table
    }

    private static let mouths = points("mouths")
    private static let discs = points("discs")
    private static let lights = points("lights")
    /// 강아지 컷마다 몸통 가운데 발끝. 컷마다 그림 폭이 달라도 몸이 같은 자리에 서게 한다.
    private static let anchors = points("anchors")

    static func mouth(_ name: String) -> CGPoint? { point(mouths[name]) }
    static func disc(_ name: String) -> CGPoint? { point(discs[name]) }

    static func light(_ name: String) -> CGPoint? { point(lights[name]) }

    private static func point(_ values: [CGFloat]?) -> CGPoint? {
        guard let values, values.count == 2 else { return nil }
        return CGPoint(x: values[0], y: values[1])
    }

    static func show(_ name: String, on sprite: SKSpriteNode) {
        let texture = texture(name)
        sprite.texture = texture
        sprite.size = pointSize(texture)
        if let anchor = point(anchors[name]) { sprite.anchorPoint = anchor }
    }

    // MARK: Baked shapes

    private static func render(_ width: CGFloat, _ height: CGFloat, _ draw: (CGContext) -> Void) -> SKTexture {
        let scale: CGFloat = 2
        let ctx = CGContext(
            data: nil, width: Int(width * scale), height: Int(height * scale), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.scaleBy(x: scale, y: scale)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        draw(ctx)
        return SKTexture(cgImage: ctx.makeImage()!)
    }

    /// 경로를 잉크 테두리 이미지로 한 번 구워서 스프라이트로 만든다.
    /// SKShapeNode는 매 프레임 테두리를 다시 계산해서 CPU를 많이 쓴다.
    static func bake(_ path: CGPath) -> SKSpriteNode {
        let box = path.boundingBoxOfPath.insetBy(dx: -2, dy: -2)
        let texture = render(box.width, box.height) { ctx in
            ctx.translateBy(x: -box.minX, y: -box.minY)
            ctx.setFillColor(snow.cgColor)
            ctx.addPath(path)
            ctx.fillPath()
            ctx.setStrokeColor(ink.cgColor)
            ctx.setLineWidth(line)
            ctx.addPath(path)
            ctx.strokePath()
        }
        let node = SKSpriteNode(texture: texture, size: box.size)
        node.anchorPoint = .zero
        node.position = box.origin
        return node
    }

    static let flake = render(10, 10) { ctx in
        ctx.setStrokeColor(ink.withAlphaComponent(0.5).cgColor)
        ctx.setLineWidth(1)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.addEllipse(in: CGRect(x: 2, y: 2, width: 6, height: 6))
        ctx.drawPath(using: .fillStroke)
    }

    static let shadow = render(60, 12) { ctx in
        ctx.setFillColor(NSColor(white: 0, alpha: 0.16).cgColor)
        ctx.fillEllipse(in: CGRect(x: 2, y: 2, width: 56, height: 8))
    }

    // MARK: Tree lights

    private static func gradient(_ stops: [(NSColor, CGFloat)]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.0.cgColor) as CFArray, locations: stops.map(\.1))!
    }

    /// 가운데가 진하고 밖으로 사라지는 빛 번짐. core는 진한 가운데의 비율
    static func halo(_ color: NSColor, core: CGFloat) -> SKTexture {
        render(80, 80) { ctx in
            let fade = gradient([
                (color.withAlphaComponent(0.85), 0), (color.withAlphaComponent(0.65), core),
                (color.withAlphaComponent(0.2), 0.6), (color.withAlphaComponent(0), 1),
            ])
            let center = CGPoint(x: 40, y: 40)
            ctx.drawRadialGradient(fade, startCenter: center, startRadius: 0, endCenter: center, endRadius: 40, options: [])
        }
    }

    /// 네 갈래 반짝이. 흰 바탕에서도 보이게 금빛 테두리를 두른다
    static let glint = render(24, 24) { ctx in
        let path = CGMutablePath()
        for index in 0..<8 {
            let radius: CGFloat = index.isMultiple(of: 2) ? 11 : 2.6
            let angle = CGFloat(index) * .pi / 4
            let point = CGPoint(x: 12 + cos(angle) * radius, y: 12 + sin(angle) * radius)
            index == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        ctx.setFillColor(NSColor(srgbRed: 1, green: 1, blue: 0.94, alpha: 1).cgColor)
        ctx.setStrokeColor(NSColor(srgbRed: 1, green: 0.74, blue: 0.2, alpha: 0.9).cgColor)
        ctx.setLineWidth(1.2)
        ctx.addPath(path)
        ctx.drawPath(using: .fillStroke)
    }
}
