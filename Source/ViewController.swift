import UIKit
import SpriteKit
import CoreGraphics

// MARK: - Game states

private enum PlayerAction {
    case idle, walk, run, jump, fall, fly, punch, crouch, prone, landing
}

private struct Controls {
    var left = false
    var right = false
    var jump = false
    var fly = false
    var punch = false
    var crouch = false
    var prone = false
}

// MARK: - Atlas support

/// A normalized crop: x/y/width/height are in the 0...1 range.
/// The rectangles are deliberately kept in one place so the exact crops
/// can be calibrated against the original PNG atlases without changing gameplay.
private struct AtlasRegion {
    let image: String
    let rect: CGRect
}

private final class RaymanAtlas {
    private var images: [String: CGImage] = [:]

    init() {
        // Add the PNGs to the Xcode target's asset catalog or copy them into the bundle.
        let names = [
            "rayman_a1", "rayman_b1", "rayman_c1", "rayman_d1",
            "rayman_e1", "rayman_f1", "rayman_g1"
        ]
        for name in names {
            if let image = UIImage(named: name)?.cgImage {
                images[name] = image
            } else if let url = Bundle.main.url(forResource: name, withExtension: "png"),
                      let image = UIImage(contentsOfFile: url.path)?.cgImage {
                images[name] = image
            }
        }
    }

    func texture(for region: AtlasRegion) -> SKTexture? {
        guard let image = images[region.image] else { return nil }
        let w = CGFloat(image.width)
        let h = CGFloat(image.height)
        let pixelRect = CGRect(
            x: region.rect.minX * w,
            y: region.rect.minY * h,
            width: region.rect.width * w,
            height: region.rect.height * h
        ).integral
        guard let cropped = image.cropping(to: pixelRect) else { return nil }
        return SKTexture(cgImage: cropped)
    }
}

// MARK: - Player rig

private final class RaymanRig: SKNode {
    private let atlas = RaymanAtlas()
    private let torso = SKSpriteNode()
    private let head = SKSpriteNode()
    private let hair = SKSpriteNode()
    private let leftHand = SKSpriteNode()
    private let rightHand = SKSpriteNode()
    private let leftFoot = SKSpriteNode()
    private let rightFoot = SKSpriteNode()
    private var action: PlayerAction = .idle
    private var animationTime: CGFloat = 0

    // IMPORTANT:
    // These are starter crop rectangles, not verified coordinates.
    // Replace them with measured normalized rectangles from your exact PNGs.
    // A region is (x, y, width, height), measured from the TOP-LEFT of the sheet.
    private let regions: [String: AtlasRegion] = [
        "head": AtlasRegion(image: "rayman_a1", rect: CGRect(x: 0.20, y: 0.08, width: 0.25, height: 0.24)),
        "hair": AtlasRegion(image: "rayman_a1", rect: CGRect(x: 0.00, y: 0.00, width: 0.20, height: 0.18)),
        "hand": AtlasRegion(image: "rayman_a1", rect: CGRect(x: 0.20, y: 0.50, width: 0.18, height: 0.18)),
        "foot": AtlasRegion(image: "rayman_a1", rect: CGRect(x: 0.00, y: 0.78, width: 0.20, height: 0.18)),
        "torso": AtlasRegion(image: "rayman_b1", rect: CGRect(x: 0.72, y: 0.65, width: 0.22, height: 0.25))
    ]

    override init() {
        super.init()
        addChild(torso)
        addChild(head)
        addChild(hair)
        addChild(leftHand)
        addChild(rightHand)
        addChild(leftFoot)
        addChild(rightFoot)
        configureSprites()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func configureSprites() {
        func apply(_ node: SKSpriteNode, key: String, size: CGSize) {
            if let region = regions[key], let texture = atlas.texture(for: region) {
                node.texture = texture
                node.size = size
            } else {
                // Visible fallback while atlas crop coordinates are being calibrated.
                node.color = key == "head" ? .orange : .white
                node.size = size
            }
        }
        apply(torso, key: "torso", size: CGSize(width: 42, height: 42))
        apply(head, key: "head", size: CGSize(width: 54, height: 45))
        apply(hair, key: "hair", size: CGSize(width: 48, height: 30))
        apply(leftHand, key: "hand", size: CGSize(width: 24, height: 24))
        apply(rightHand, key: "hand", size: CGSize(width: 24, height: 24))
        apply(leftFoot, key: "foot", size: CGSize(width: 28, height: 18))
        apply(rightFoot, key: "foot", size: CGSize(width: 28, height: 18))
        layoutRig()
    }

    private func layoutRig() {
        torso.position = CGPoint(x: 0, y: 0)
        head.position = CGPoint(x: 5, y: 31)
        hair.position = CGPoint(x: -3, y: 54)
        leftHand.position = CGPoint(x: -30, y: -3)
        rightHand.position = CGPoint(x: 30, y: -3)
        leftFoot.position = CGPoint(x: -13, y: -28)
        rightFoot.position = CGPoint(x: 15, y: -28)
    }

    func setAction(_ newAction: PlayerAction) {
        guard action != newAction else { return }
        action = newAction
        animationTime = 0
    }

    func update(_ dt: CGFloat, velocityX: CGFloat, onGround: Bool) {
        animationTime += dt
        let t = animationTime
        let moving = abs(velocityX) > 8

        switch action {
        case .idle:
            torso.yScale = 1 + sin(t * 3) * 0.025
            head.position.y = 31 + sin(t * 3) * 1.5
            hair.zRotation = sin(t * 2) * 0.04
            leftHand.zRotation = 0
            rightHand.zRotation = 0
            leftFoot.zRotation = 0
            rightFoot.zRotation = 0

        case .walk, .run:
            let speed: CGFloat = action == .run ? 15 : 9
            let swing = sin(t * speed)
            leftFoot.position.y = -28 + max(0, swing) * 10
            rightFoot.position.y = -28 + max(0, -swing) * 10
            leftFoot.zRotation = swing * 0.35
            rightFoot.zRotation = -swing * 0.35
            leftHand.zRotation = -swing * 0.45
            rightHand.zRotation = swing * 0.45
            torso.yScale = 1 + abs(swing) * 0.035

        case .jump, .fall:
            leftFoot.position.y = -20
            rightFoot.position.y = -22
            leftFoot.zRotation = -0.35
            rightFoot.zRotation = 0.35
            leftHand.zRotation = -0.7
            rightHand.zRotation = 0.7
            hair.zRotation = -0.15

        case .fly:
            hair.zRotation = sin(t * 24) * 0.55
            hair.yScale = 1.15
            leftHand.zRotation = -0.8
            rightHand.zRotation = 0.8
            leftFoot.zRotation = -0.2
            rightFoot.zRotation = 0.2

        case .punch:
            rightHand.position = CGPoint(x: 48, y: 2)
            rightHand.xScale = 1.5
            leftHand.zRotation = -0.4

        case .crouch, .prone:
            torso.yScale = 0.65
            head.position.y = action == .prone ? 5 : 17
            hair.position.y = action == .prone ? 25 : 37
            leftFoot.position.y = -20
            rightFoot.position.y = -20

        case .landing:
            torso.yScale = 0.72 + min(0.28, t * 2)
            leftFoot.position.y = -28
            rightFoot.position.y = -28
        }
        if action != .punch {
            rightHand.position = CGPoint(x: 30, y: -3)
            rightHand.xScale = 1
        }
        if action != .fly {
            hair.yScale = 1
        }
        if !onGround && action == .idle {
            setAction(.fall)
        }
        _ = moving
    }
}

// MARK: - Game scene

private final class RaymanScene: SKScene {
    private let player = RaymanRig()
    private let ground = SKShapeNode()
    private let backgroundNode = SKSpriteNode(color: SKColor(red: 0.35, green: 0.72, blue: 0.92, alpha: 1), size: .zero)
    private var controls = Controls()
    private var lastUpdate: TimeInterval = 0
    private var velocity = CGVector(dx: 0, dy: 0)
    private var onGround = true
    private var facing: CGFloat = 1
    private let gravity: CGFloat = -1450
    private let groundY: CGFloat = 90
    private var worldOffset: CGFloat = 0

    override func didMove(to view: SKView) {
        backgroundColor = SKColor(red: 0.40, green: 0.76, blue: 0.94, alpha: 1)
        backgroundNode.size = CGSize(width: size.width * 3, height: size.height)
        backgroundNode.position = CGPoint(x: size.width / 2, y: size.height / 2)
        backgroundNode.zPosition = -20
        addChild(backgroundNode)

        ground.path = CGPath(rect: CGRect(x: -5000, y: 0, width: 12000, height: groundY), transform: nil)
        ground.fillColor = SKColor(red: 0.25, green: 0.58, blue: 0.22, alpha: 1)
        ground.strokeColor = .clear
        ground.zPosition = -1
        addChild(ground)

        player.position = CGPoint(x: size.width * 0.28, y: groundY + 45)
        player.zPosition = 10
        addChild(player)
        addPlatforms()
    }

    private func addPlatforms() {
        for i in 0..<8 {
            let platform = SKShapeNode(rectOf: CGSize(width: 115, height: 18), cornerRadius: 8)
            platform.fillColor = SKColor(red: 0.48, green: 0.30, blue: 0.15, alpha: 1)
            platform.strokeColor = .clear
            platform.position = CGPoint(x: CGFloat(i) * 230 + 170, y: groundY + 120 + CGFloat(i % 3) * 38)
            platform.zPosition = 1
            platform.name = "platform"
            addChild(platform)
        }
    }

    func setControls(_ value: Controls) { controls = value }

    override func update(_ currentTime: TimeInterval) {
        let dt: CGFloat
        if lastUpdate == 0 { dt = 1.0 / 60.0 }
        else { dt = CGFloat(min(1.0 / 30.0, currentTime - lastUpdate)) }
        lastUpdate = currentTime
        simulate(dt)
    }

    private func simulate(_ dt: CGFloat) {
        let acceleration: CGFloat = 1900
        let maxSpeed: CGFloat = controls.right || controls.left ? 285 : 0

        if controls.left {
            velocity.dx = max(velocity.dx - acceleration * dt, -maxSpeed)
            facing = -1
        } else if controls.right {
            velocity.dx = min(velocity.dx + acceleration * dt, maxSpeed)
            facing = 1
        } else {
            velocity.dx *= pow(0.0008, dt)
            if abs(velocity.dx) < 5 { velocity.dx = 0 }
        }

        if controls.jump && onGround {
            velocity.dy = 590
            onGround = false
        }

        if controls.fly && !onGround {
            // Gentle lift while held; release to resume normal falling.
            velocity.dy = max(velocity.dy, 105)
        }

        velocity.dy += gravity * dt
        player.position.x += velocity.dx * dt
        player.position.y += velocity.dy * dt

        // Simple ground collision.
        if player.position.y <= groundY + 44 {
            if !onGround && velocity.dy < -120 {
                player.setAction(.landing)
            }
            player.position.y = groundY + 44
            velocity.dy = 0
            onGround = true
        } else {
            onGround = false
        }

        // Platform collision from above.
        for node in children where node.name == "platform" {
            let p = node.position
            let withinX = abs(player.position.x - p.x) < 56
            let crossedTop = player.position.y - 44 <= p.y + 9 &&
                             player.position.y - 44 >= p.y - 16 &&
                             velocity.dy <= 0
            if withinX && crossedTop {
                player.position.y = p.y + 9 + 44
                velocity.dy = 0
                onGround = true
            }
        }

        if player.position.x > size.width * 0.62 {
            let shift = (player.position.x - size.width * 0.62)
            player.position.x -= shift
            worldOffset += shift
            for node in children where node !== player && node !== ground && node !== backgroundNode {
                node.position.x -= shift
            }
            backgroundNode.position.x -= shift * 0.12
        }
        player.xScale = facing

        let action: PlayerAction
        if controls.prone && onGround { action = .prone }
        else if controls.crouch && onGround { action = .crouch }
        else if controls.punch { action = .punch }
        else if controls.fly && !onGround { action = .fly }
        else if !onGround { action = velocity.dy > 0 ? .jump : .fall }
        else if abs(velocity.dx) > 180 { action = .run }
        else if abs(velocity.dx) > 8 { action = .walk }
        else { action = .idle }

        player.setAction(action)
        player.update(dt, velocityX: velocity.dx, onGround: onGround)

        // Jump is edge-triggered by the UI controller.
        if !controls.jump { /* ready for next press */ }
    }
}

// MARK: - Touch controls

private final class GameButton: UIButton {
    let controlName: String
    init(_ title: String, controlName: String) {
        self.controlName = controlName
        super.init(frame: .zero)
        setTitle(title, for: .normal)
        titleLabel?.font = .boldSystemFont(ofSize: 20)
        backgroundColor = UIColor.black.withAlphaComponent(0.38)
        layer.borderColor = UIColor.white.withAlphaComponent(0.65).cgColor
        layer.borderWidth = 2
        layer.cornerRadius = 30
        setTitleColor(.white, for: .normal)
        isExclusiveTouch = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class ViewController: UIViewController {
    private let skView = SKView()
    private let scene = RaymanScene(size: CGSize(width: 844, height: 390))
    private var controls = Controls()
    private var jumpWasDown = false

    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        skView.ignoresSiblingOrder = true
        skView.isMultipleTouchEnabled = true
        skView.presentScene(scene)
        view.addSubview(skView)
        skView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            skView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            skView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            skView.topAnchor.constraint(equalTo: view.topAnchor),
            skView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        buildControls()
    }

    private func buildControls() {
        addButton("◀", name: "left", frame: CGRect(x: 24, y: 0, width: 64, height: 64))
        addButton("▶", name: "right", frame: CGRect(x: 98, y: 0, width: 64, height: 64))
        addButton("JUMP", name: "jump", frame: CGRect(x: 0, y: 0, width: 76, height: 58))
        addButton("FLY", name: "fly", frame: CGRect(x: 0, y: 0, width: 66, height: 58))
        addButton("HIT", name: "punch", frame: CGRect(x: 0, y: 0, width: 66, height: 58))
        addButton("↓", name: "crouch", frame: CGRect(x: 0, y: 0, width: 58, height: 58))
        addButton("PRONE", name: "prone", frame: CGRect(x: 0, y: 0, width: 72, height: 58))
        layoutButtons()
    }

    private var buttons: [GameButton] = []

    private func addButton(_ title: String, name: String, frame: CGRect) {
        let button = GameButton(title, controlName: name)
        button.frame = frame
        button.addTarget(self, action: #selector(buttonDown(_:)), for: [.touchDown, .touchDragEnter])
        button.addTarget(self, action: #selector(buttonUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        view.addSubview(button)
        buttons.append(button)
    }

    private func layoutButtons() {
        guard buttons.count == 7 else { return }
        let safe = view.safeAreaInsets
        buttons[0].frame.origin = CGPoint(x: 24, y: view.bounds.height - safe.bottom - 82)
        buttons[1].frame.origin = CGPoint(x: 98, y: view.bounds.height - safe.bottom - 82)
        buttons[2].frame.origin = CGPoint(x: view.bounds.width - 92, y: view.bounds.height - safe.bottom - 82)
        buttons[3].frame.origin = CGPoint(x: view.bounds.width - 166, y: view.bounds.height - safe.bottom - 148)
        buttons[4].frame.origin = CGPoint(x: view.bounds.width - 166, y: view.bounds.height - safe.bottom - 72)
        buttons[5].frame.origin = CGPoint(x: view.bounds.width - 238, y: view.bounds.height - safe.bottom - 72)
        buttons[6].frame.origin = CGPoint(x: view.bounds.width - 246, y: view.bounds.height - safe.bottom - 142)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutButtons()
        scene.size = skView.bounds.size
    }

    @objc private func buttonDown(_ sender: GameButton) {
        setControl(sender.controlName, pressed: true)
    }

    @objc private func buttonUp(_ sender: GameButton) {
        setControl(sender.controlName, pressed: false)
    }

    private func setControl(_ name: String, pressed: Bool) {
        switch name {
        case "left": controls.left = pressed
        case "right": controls.right = pressed
        case "jump":
            // Trigger a single jump on press, not continuously while held.
            if pressed && !jumpWasDown { controls.jump = true }
            if !pressed { controls.jump = false }
            jumpWasDown = pressed
        case "fly": controls.fly = pressed
        case "punch": controls.punch = pressed
        case "crouch": controls.crouch = pressed
        case "prone": controls.prone = pressed
        default: break
        }
        scene.setControls(controls)
    }
}
