import UIKit

private enum SpriteSheetCropper {
    /// Crops a normalized (0.0...1.0) rectangle so it adapts to any PNG resolution.
    /// The result is redrawn into its own bitmap so the full sheet can be released.
    static func cropNormalized(image: UIImage, normRect: CGRect) -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)

        let pixelRect = CGRect(
            x: normRect.origin.x * width,
            y: normRect.origin.y * height,
            width: normRect.size.width * width,
            height: normRect.size.height * height
        ).integral

        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let clamped = pixelRect.intersection(bounds)
        guard !clamped.isNull, clamped.width > 2, clamped.height > 2 else { return nil }

        guard let croppedCG = cgImage.cropping(to: clamped) else { return nil }
        let scale = image.scale
        let size = CGSize(width: clamped.width / scale, height: clamped.height / scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        format.opaque = false
        let src = UIImage(cgImage: croppedCG, scale: scale, orientation: image.imageOrientation)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            src.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

final class ViewController: UIViewController {
    // World and game loop
    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0

    // Scrolling room and entities
    private let roomBackground = UIView()
    private let worldContainer = UIView()
    private let floorView = UIView()
    private let platformView = UIView()
    private let upperPlatformView = UIView()
    private let hazardTargetView = UIView()
    private let attackSpriteView = UIImageView()
    private let fullHeightInflateView = UIImageView()

    // HUD
    private let statusContainer = UIView()
    private let portraitView = UIImageView()
    private let statusLabel = UILabel()

    // Composite character rig container and body parts
    private let characterRigView = UIView()
    private let torsoView = UIImageView()
    private let headView = UIImageView()
    private let hairView = UIImageView()
    private let eyesView = UIImageView()
    private let frontHandView = UIImageView()
    private let backHandView = UIImageView()
    private let frontFootView = UIImageView()
    private let backFootView = UIImageView()
    private let deathBallView = UIImageView()

    // Left virtual stick
    private let stickBaseView = UIView()
    private let stickKnobView = UIView()
    private var stickActiveTouch: UITouch?
    private var stickInputX: CGFloat = 0 // -1.0 ... +1.0
    private let stickMaxRadius: CGFloat = 44

    // Right action buttons
    private let jumpButton = UIButton(type: .system)
    private let attackButton = UIButton(type: .system)
    private let resetButton = UIButton(type: .system)

    // Player physics and state
    private var worldWidth: CGFloat = 1200
    private var cameraOffsetX: CGFloat = 0
    private var playerPos: CGPoint = .zero
    private var playerVel: CGPoint = .zero
    private var facingRight: Bool = true
    private var isGrounded: Bool = false
    private var isJumpHeld: Bool = false
    private var isGliding: Bool = false
    private var isInflatingFullHeight: Bool = false
    private var isDeadBall: Bool = false
    private var inflateTimer: CGFloat = 0
    private var attackTimer: CGFloat = 0
    private var hitFlashTimer: CGFloat = 0
    private var animPhase: CGFloat = 0

    private let playerSize = CGSize(width: 72, height: 88)
    private let moveSpeed: CGFloat = 250
    private let jumpVelocity: CGFloat = -550
    private let gravity: CGFloat = 1350
    private let glideGravity: CGFloat = 340
    private let maxGlideFallSpeed: CGFloat = 115
    private let attackDuration: CGFloat = 0.24
    private let fullHeightInflateDuration: CGFloat = 0.80

    // Loaded sheets and cropped parts
    private var sheetA: UIImage?
    private var sheetF: UIImage?
    private var sheetG: UIImage?
    private var uiBarPortrait: UIImage?

    private var torsoSprite: UIImage?
    private var headSprite: UIImage?
    private var hairSprite: UIImage?

    private let sheetAFileName = "rayman_a1"
    private let sheetFFileName = "rayman_f1"
    private let sheetGFileName = "rayman_g1"
    private let uiBarPortraitFileName = "ui_bar_rayman_a1"


    private var handSprite: UIImage?
    private var footSprite: UIImage?
    private var eyesSprite: UIImage?
    private var attackSprite: UIImage?
    private var inflateSprite: UIImage?
    private var deathBallSprite: UIImage?
    private var spritesLoaded = false

    private enum Crop {
        static let torso = CGRect(x: 0.05, y: 0.40, width: 0.18, height: 0.30)
        static let head = CGRect(x: 0.05, y: 0.10, width: 0.18, height: 0.25)
        static let hair = CGRect(x: 0.25, y: 0.10, width: 0.20, height: 0.20)
        static let hand = CGRect(x: 0.05, y: 0.10, width: 0.08, height: 0.12)
        static let foot = CGRect(x: 0.15, y: 0.10, width: 0.10, height: 0.10)
        static let eyes = CGRect(x: 0.30, y: 0.10, width: 0.10, height: 0.08)
        static let attack = CGRect(x: 0.05, y: 0.10, width: 0.12, height: 0.12)
        static let inflate = CGRect(x: 0.30, y: 0.10, width: 0.30, height: 0.40)
        static let deathBall = CGRect(x: 0.65, y: 0.10, width: 0.15, height: 0.20)
    }

    private enum PlaceholderShape {
        case rect
        case roundedRect
        case ellipse
    }

    private let torsoSize = CGSize(width: 34, height: 38)
    private let headSize = CGSize(width: 36, height: 32)
    private let eyesSize = CGSize(width: 18, height: 12)
    private let hairSize = CGSize(width: 44, height: 22)
    private let handSize = CGSize(width: 20, height: 20)
    private let footSize = CGSize(width: 24, height: 16)
    private let ballRadius: CGFloat = 28
    private let footHalfWidth: CGFloat = 20
    private let inflateMaxScale: CGFloat = 1.65

    private let bgGradient = CAGradientLayer()
    private var worldBuilt = false
    private var platformRects: [CGRect] = []
    private var hazardActive = true
    private var glidePhase: CGFloat = 0
    private var ballAngle: CGFloat = 0
    private var stickHomeCenter: CGPoint = .zero
    private var lastStatusText = ""

    override var prefersStatusBarHidden: Bool { true }
    override var shouldAutorotate: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    deinit {
        displayLink?.invalidate()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.isMultipleTouchEnabled = true

        loadSpriteSheets()
        buildHierarchy()
        applySprites()
        configureHUD()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds.width > 0, view.bounds.height > 0 else { return }
        roomBackground.frame = view.bounds
        bgGradient.frame = roomBackground.bounds
        layoutHUD()
        layoutWorld()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startDisplayLink()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopDisplayLink()
    }

    // MARK: - Sprites

    private func loadPNG(named name: String) -> UIImage? {
        if let path = Bundle.main.path(forResource: name, ofType: "png"),
           let image = UIImage(contentsOfFile: path) {
            return image
        }
        return UIImage(named: name)
    }

    private func loadSpriteSheets() {
        guard !spritesLoaded else { return }
        spritesLoaded = true

        sheetA = loadPNG(named: sheetAFileName)
        sheetF = loadPNG(named: sheetFFileName)
        sheetG = loadPNG(named: sheetGFileName)
        uiBarPortrait = loadPNG(named: uiBarPortraitFileName)

        func crop(_ sheet: UIImage?, _ rect: CGRect) -> UIImage? {
            guard let sheet = sheet else { return nil }
            return SpriteSheetCropper.cropNormalized(image: sheet, normRect: rect)
        }

        let purple = UIColor(red: 0.55, green: 0.25, blue: 0.78, alpha: 1)
        let beige = UIColor(red: 0.96, green: 0.84, blue: 0.68, alpha: 1)
        let yellow = UIColor(red: 0.98, green: 0.85, blue: 0.20, alpha: 1)

        torsoSprite = crop(sheetA, Crop.torso)
            ?? makePlaceholder(size: torsoSize, color: purple, shape: .roundedRect)
        headSprite = crop(sheetA, Crop.head)
            ?? makePlaceholder(size: headSize, color: beige, shape: .roundedRect)
        hairSprite = crop(sheetA, Crop.hair)
            ?? makePlaceholder(size: hairSize, color: yellow, shape: .roundedRect)

        handSprite = crop(sheetF, Crop.hand)
            ?? makePlaceholder(size: handSize, color: beige, shape: .ellipse)
        footSprite = crop(sheetF, Crop.foot)
            ?? makePlaceholder(size: footSize, color: yellow, shape: .roundedRect)
        eyesSprite = crop(sheetF, Crop.eyes) ?? makeEyesPlaceholder(size: eyesSize)

        attackSprite = crop(sheetG, Crop.attack)
            ?? makePlaceholder(size: CGSize(width: 40, height: 40),
                               color: UIColor(white: 1, alpha: 0.9), shape: .ellipse)
        inflateSprite = crop(sheetG, Crop.inflate)
            ?? makePlaceholder(size: CGSize(width: 120, height: 140),
                               color: UIColor(red: 1, green: 0.55, blue: 0.75, alpha: 0.8), shape: .ellipse)
        deathBallSprite = crop(sheetG, Crop.deathBall)
            ?? makePlaceholder(size: CGSize(width: 56, height: 56),
                               color: UIColor(red: 0.42, green: 0.30, blue: 0.62, alpha: 1), shape: .ellipse)

        if uiBarPortrait == nil {
            uiBarPortrait = makePlaceholder(size: CGSize(width: 40, height: 40), color: beige, shape: .ellipse)
        }

        sheetA = nil
        sheetF = nil
        sheetG = nil
    }

    private func makePlaceholder(size: CGSize, color: UIColor, shape: PlaceholderShape) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let path: UIBezierPath
            switch shape {
            case .rect:
                path = UIBezierPath(rect: rect)
            case .roundedRect:
                path = UIBezierPath(roundedRect: rect, cornerRadius: min(size.width, size.height) * 0.3)
            case .ellipse:
                path = UIBezierPath(ovalIn: rect)
            }
            color.setFill()
            path.fill()
            UIColor(white: 0, alpha: 0.4).setStroke()
            path.lineWidth = 2
            path.stroke()
        }
    }

    private func makeEyesPlaceholder(size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            UIColor.white.setFill()
            ctx.cgContext.fillEllipse(in: rect.insetBy(dx: 0.5, dy: 0.5))
            UIColor.black.setFill()
            let r: CGFloat = 2.5
            ctx.cgContext.fillEllipse(in: CGRect(x: size.width * 0.3 - r, y: size.height / 2 - r, width: r * 2, height: r * 2))
            ctx.cgContext.fillEllipse(in: CGRect(x: size.width * 0.7 - r, y: size.height / 2 - r, width: r * 2, height: r * 2))
        }
    }

    private func configureImageView(_ imageView: UIImageView, image: UIImage?, size: CGSize) {
        imageView.image = image
        imageView.contentMode = .scaleToFill
        imageView.bounds = CGRect(origin: .zero, size: size)
        imageView.isUserInteractionEnabled = false
    }

    private func applySprites() {
        configureImageView(torsoView, image: torsoSprite, size: torsoSize)
        configureImageView(headView, image: headSprite, size: headSize)
        configureImageView(hairView, image: hairSprite, size: hairSize)
        configureImageView(eyesView, image: eyesSprite, size: eyesSize)
        configureImageView(frontHandView, image: handSprite, size: handSize)
        configureImageView(backHandView, image: handSprite, size: handSize)
        configureImageView(frontFootView, image: footSprite, size: footSize)
        configureImageView(backFootView, image: footSprite, size: footSize)
        configureImageView(deathBallView, image: deathBallSprite, size: CGSize(width: ballRadius * 2, height: ballRadius * 2))
        configureImageView(attackSpriteView, image: attackSprite, size: CGSize(width: 40, height: 40))
        configureImageView(fullHeightInflateView, image: inflateSprite, size: playerSize)
        portraitView.image = uiBarPortrait
        portraitView.contentMode = .scaleAspectFit
    }

    // MARK: - Setup

    private func buildHierarchy() {
        bgGradient.colors = [
            UIColor(red: 0.45, green: 0.68, blue: 0.92, alpha: 1).cgColor,
            UIColor(red: 0.85, green: 0.93, blue: 1.0, alpha: 1).cgColor
        ]
        roomBackground.layer.addSublayer(bgGradient)
        roomBackground.isUserInteractionEnabled = false
        view.addSubview(roomBackground)

        worldContainer.isUserInteractionEnabled = false
        view.addSubview(worldContainer)

        floorView.backgroundColor = UIColor(red: 0.42, green: 0.30, blue: 0.20, alpha: 1)
        platformView.backgroundColor = UIColor(red: 0.72, green: 0.58, blue: 0.38, alpha: 1)
        upperPlatformView.backgroundColor = UIColor(red: 0.62, green: 0.70, blue: 0.40, alpha: 1)
        hazardTargetView.backgroundColor = UIColor(red: 0.88, green: 0.15, blue: 0.18, alpha: 1)
        hazardTargetView.layer.cornerRadius = 6
        platformView.layer.cornerRadius = 4
        upperPlatformView.layer.cornerRadius = 4

        worldContainer.addSubview(floorView)
        worldContainer.addSubview(platformView)
        worldContainer.addSubview(upperPlatformView)
        worldContainer.addSubview(hazardTargetView)
        worldContainer.addSubview(fullHeightInflateView)
        worldContainer.addSubview(characterRigView)
        worldContainer.addSubview(deathBallView)
        worldContainer.addSubview(attackSpriteView)

        characterRigView.isUserInteractionEnabled = false
        characterRigView.bounds = CGRect(origin: .zero, size: playerSize)
        characterRigView.addSubview(backHandView)
        characterRigView.addSubview(backFootView)
        characterRigView.addSubview(torsoView)
        characterRigView.addSubview(headView)
        characterRigView.addSubview(eyesView)
        characterRigView.addSubview(hairView)
        characterRigView.addSubview(frontFootView)
        characterRigView.addSubview(frontHandView)

        deathBallView.isHidden = true
        attackSpriteView.isHidden = true
        fullHeightInflateView.isHidden = true
    }

    private func configureHUD() {
        statusContainer.backgroundColor = UIColor(white: 0, alpha: 0.35)
        statusContainer.layer.cornerRadius = 10
        statusContainer.isUserInteractionEnabled = false
        view.addSubview(statusContainer)

        portraitView.frame = CGRect(x: 6, y: 6, width: 40, height: 40)
        statusContainer.addSubview(portraitView)

        statusLabel.frame = CGRect(x: 52, y: 6, width: 118, height: 40)
        statusLabel.textColor = .white
        statusLabel.font = UIFont.boldSystemFont(ofSize: 13)
        statusLabel.numberOfLines = 2
        statusContainer.addSubview(statusLabel)

        stickBaseView.bounds = CGRect(x: 0, y: 0, width: 110, height: 110)
        stickBaseView.backgroundColor = UIColor(white: 1, alpha: 0.18)
        stickBaseView.layer.cornerRadius = 55
        stickBaseView.layer.borderWidth = 2
        stickBaseView.layer.borderColor = UIColor(white: 1, alpha: 0.5).cgColor
        stickBaseView.isUserInteractionEnabled = false
        stickBaseView.alpha = 0.5
        view.addSubview(stickBaseView)

        stickKnobView.bounds = CGRect(x: 0, y: 0, width: 50, height: 50)
        stickKnobView.backgroundColor = UIColor(white: 1, alpha: 0.7)
        stickKnobView.layer.cornerRadius = 25
        stickKnobView.center = CGPoint(x: 55, y: 55)
        stickKnobView.isUserInteractionEnabled = false
        stickBaseView.addSubview(stickKnobView)

        styleButton(jumpButton, title: "Jump", color: UIColor(red: 0.2, green: 0.7, blue: 0.3, alpha: 1))
        styleButton(attackButton, title: "Attack", color: UIColor(red: 0.9, green: 0.4, blue: 0.2, alpha: 1))
        styleButton(resetButton, title: "Reset", color: UIColor(red: 0.3, green: 0.3, blue: 0.7, alpha: 1))

        jumpButton.addTarget(self, action: #selector(jumpDown), for: .touchDown)
        jumpButton.addTarget(self, action: #selector(jumpUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        attackButton.addTarget(self, action: #selector(attackDown), for: .touchDown)
        resetButton.addTarget(self, action: #selector(resetTapped), for: .touchUpInside)

        view.addSubview(jumpButton)
        view.addSubview(attackButton)
        view.addSubview(resetButton)
    }

    private func styleButton(_ button: UIButton, title: String, color: UIColor) {
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 15)
        button.backgroundColor = color.withAlphaComponent(0.65)
        button.layer.borderWidth = 2
        button.layer.borderColor = UIColor(white: 1, alpha: 0.6).cgColor
    }

    private func layoutHUD() {
        let safe = view.safeAreaInsets
        let w = view.bounds.width
        let h = view.bounds.height

        statusContainer.frame = CGRect(x: safe.left + 12, y: safe.top + 8, width: 176, height: 52)

        stickHomeCenter = CGPoint(x: safe.left + 90, y: h - safe.bottom - 80)
        if stickActiveTouch == nil {
            stickBaseView.center = stickHomeCenter
        }

        let jumpSize: CGFloat = 76
        jumpButton.frame = CGRect(x: w - safe.right - 24 - jumpSize,
                                  y: h - safe.bottom - 24 - jumpSize,
                                  width: jumpSize, height: jumpSize)
        jumpButton.layer.cornerRadius = jumpSize / 2

        let attackSize: CGFloat = 70
        attackButton.frame = CGRect(x: jumpButton.frame.minX - 16 - attackSize,
                                    y: jumpButton.frame.minY + 22,
                                    width: attackSize, height: attackSize)
        attackButton.layer.cornerRadius = attackSize / 2

        resetButton.frame = CGRect(x: w - safe.right - 12 - 72, y: safe.top + 10, width: 72, height: 36)
        resetButton.layer.cornerRadius = 18
    }

    private func layoutWorld() {
        let h = view.bounds.height
        let floorHeight: CGFloat = 56
        let floorTop = h - floorHeight

        worldContainer.frame = CGRect(x: -cameraOffsetX, y: 0, width: worldWidth, height: h)
        floorView.frame = CGRect(x: 0, y: floorTop, width: worldWidth, height: floorHeight)
        platformView.frame = CGRect(x: 380, y: floorTop - 92, width: 220, height: 16)
        upperPlatformView.frame = CGRect(x: 640, y: floorTop - 184, width: 200, height: 16)
        hazardTargetView.frame = CGRect(x: 960, y: floorTop - 36, width: 56, height: 36)
        platformRects = [platformView.frame, upperPlatformView.frame]

        if !worldBuilt {
            worldBuilt = true
            resetGame()
        }
    }

    // MARK: - Display link

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        let proxy = DisplayLinkProxy(target: self)
        let link = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.tick(_:)))
        link.preferredFramesPerSecond = 60
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTimestamp = 0
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = 0
    }

    fileprivate func step(_ link: CADisplayLink) {
        var dt: CFTimeInterval = 1.0 / 60.0
        if lastTimestamp != 0 {
            dt = link.timestamp - lastTimestamp
        }
        lastTimestamp = link.timestamp
        dt = min(max(dt, 0), 1.0 / 30.0)
        update(dt: CGFloat(dt))
    }

    // MARK: - Controls

    @objc private func jumpDown() {
        isJumpHeld = true
        if isGrounded && !isDeadBall && !isInflatingFullHeight {
            playerVel.y = jumpVelocity
            isGrounded = false
        }
    }

    @objc private func jumpUp() {
        isJumpHeld = false
        if !isDeadBall && !isInflatingFullHeight && playerVel.y < jumpVelocity * 0.45 {
            playerVel.y *= 0.5
        }
    }

    @objc private func attackDown() {
        guard !isDeadBall, !isInflatingFullHeight, attackTimer <= 0 else { return }
        attackTimer = attackDuration
    }

    @objc private func resetTapped() {
        resetGame()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard stickActiveTouch == nil else { break }
            let p = touch.location(in: view)
            if p.x < view.bounds.width * 0.5 && p.y > view.bounds.height * 0.25 {
                stickActiveTouch = touch
                let safe = view.safeAreaInsets
                let cx = min(max(p.x, safe.left + 55), view.bounds.width * 0.5)
                let cy = min(max(p.y, view.bounds.height * 0.25 + 55), view.bounds.height - safe.bottom - 55)
                stickBaseView.center = CGPoint(x: cx, y: cy)
                stickBaseView.alpha = 0.9
                updateStick(with: touch)
            }
        }
        super.touchesBegan(touches, with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let active = stickActiveTouch, touches.contains(active) {
            updateStick(with: active)
        }
        super.touchesMoved(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let active = stickActiveTouch, touches.contains(active) {
            releaseStick()
        }
        super.touchesEnded(touches, with: event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let active = stickActiveTouch, touches.contains(active) {
            releaseStick()
        }
        super.touchesCancelled(touches, with: event)
    }

    private func updateStick(with touch: UITouch) {
        let p = touch.location(in: view)
        var dx = p.x - stickBaseView.center.x
        var dy = p.y - stickBaseView.center.y
        let dist = hypot(dx, dy)
        if dist > stickMaxRadius {
            let k = stickMaxRadius / dist
            dx *= k
            dy *= k
        }
        stickKnobView.center = CGPoint(x: stickBaseView.bounds.width / 2 + dx,
                                       y: stickBaseView.bounds.height / 2 + dy)
        let raw = dx / stickMaxRadius
        stickInputX = abs(raw) < 0.12 ? 0 : raw
    }

    private func releaseStick() {
        stickActiveTouch = nil
        stickInputX = 0
        stickKnobView.center = CGPoint(x: stickBaseView.bounds.width / 2, y: stickBaseView.bounds.height / 2)
        stickBaseView.center = stickHomeCenter
        stickBaseView.alpha = 0.5
    }

    // MARK: - State

    private func resetGame() {
        playerPos = CGPoint(x: 80, y: groundY)
        playerVel = .zero
        facingRight = true
        isGrounded = true
        isGliding = false
        isInflatingFullHeight = false
        isDeadBall = false
        inflateTimer = 0
        attackTimer = 0
        hitFlashTimer = 0
        animPhase = 0
        glidePhase = 0
        ballAngle = 0
        hazardActive = true
        hazardTargetView.alpha = 1
        cameraOffsetX = 0
        setBodyHidden(false)
        deathBallView.isHidden = true
        attackSpriteView.isHidden = true
        fullHeightInflateView.isHidden = true
        characterRigView.transform = .identity
        characterRigView.alpha = 1
        lastStatusText = ""
        updateRig(dt: 0)
        updateCamera(dt: 1)
        updateStatus()
    }

    private var groundY: CGFloat {
        return floorView.frame.minY
    }

    private func setBodyHidden(_ hidden: Bool) {
        torsoView.isHidden = hidden
        headView.isHidden = hidden
        hairView.isHidden = hidden
        eyesView.isHidden = hidden
        frontHandView.isHidden = hidden
        backHandView.isHidden = hidden
        frontFootView.isHidden = hidden
        backFootView.isHidden = hidden
    }

    private func startInflate() {
        isInflatingFullHeight = true
        inflateTimer = 0
        isGliding = false
        isGrounded = false
        attackTimer = 0
        hitFlashTimer = 0.4
        playerVel = CGPoint(x: 0, y: -40)
        fullHeightInflateView.isHidden = false
    }

    private func becomeBall() {
        isInflatingFullHeight = false
        isDeadBall = true
        isGrounded = false
        ballAngle = 0
        playerVel = CGPoint(x: facingRight ? -160 : 160, y: -380)
        setBodyHidden(true)
        characterRigView.transform = .identity
        characterRigView.alpha = 1
        fullHeightInflateView.isHidden = true
        attackSpriteView.isHidden = true
        deathBallView.isHidden = false
    }

    // MARK: - Physics

    private func landingSurface(prevBottom: CGFloat, newBottom: CGFloat, centerX: CGFloat, halfWidth: CGFloat) -> CGFloat? {
        var best: CGFloat?
        let ground = groundY
        if newBottom >= ground {
            best = ground
        }
        for rect in platformRects {
            guard centerX + halfWidth > rect.minX, centerX - halfWidth < rect.maxX else { continue }
            if prevBottom <= rect.minY + 1 && newBottom >= rect.minY {
                if let current = best {
                    if rect.minY < current { best = rect.minY }
                } else {
                    best = rect.minY
                }
            }
        }
        return best
    }

    private func attackProgress() -> CGFloat {
        guard attackTimer > 0 else { return 0 }
        let t = 1 - attackTimer / attackDuration
        return sin(t * .pi)
    }

    private func fistWorldCenter() -> CGPoint {
        let dir: CGFloat = facingRight ? 1 : -1
        let p = attackProgress()
        return CGPoint(x: playerPos.x + dir * (22 + 75 * p),
                       y: playerPos.y - playerSize.height / 2 + 6)
    }

    private func update(dt: CGFloat) {
        guard worldBuilt else { return }

        if hitFlashTimer > 0 { hitFlashTimer = max(0, hitFlashTimer - dt) }
        if attackTimer > 0 { attackTimer = max(0, attackTimer - dt) }

        if isDeadBall {
            updateDeadBall(dt: dt)
        } else if isInflatingFullHeight {
            updateInflate(dt: dt)
        } else {
            updateAlive(dt: dt)
        }

        updateCamera(dt: dt)
        updateRig(dt: dt)
        updateStatus()
    }

    private func updateAlive(dt: CGFloat) {
        let target = stickInputX * moveSpeed
        let k = min(1, dt * (isGrounded ? 16 : 8))
        playerVel.x += (target - playerVel.x) * k
        if abs(stickInputX) > 0.15 {
            facingRight = stickInputX > 0
        }

        isGliding = isJumpHeld && !isGrounded && playerVel.y > 0
        if isGliding {
            playerVel.y += glideGravity * dt
            playerVel.y = min(playerVel.y, maxGlideFallSpeed)
        } else {
            playerVel.y += gravity * dt
        }

        let prevBottom = playerPos.y
        playerPos.x += playerVel.x * dt
        playerPos.x = min(max(playerPos.x, 24), worldWidth - 24)
        playerPos.y += playerVel.y * dt

        isGrounded = false
        if playerVel.y >= 0,
           let surface = landingSurface(prevBottom: prevBottom, newBottom: playerPos.y,
                                        centerX: playerPos.x, halfWidth: footHalfWidth) {
            playerPos.y = surface
            playerVel.y = 0
            isGrounded = true
            isGliding = false
        }

        if playerPos.y - playerSize.height < 0 {
            playerPos.y = playerSize.height
            if playerVel.y < 0 { playerVel.y = 0 }
        }

        if attackTimer > 0 && hazardActive {
            let f = fistWorldCenter()
            let fistRect = CGRect(x: f.x - 16, y: f.y - 16, width: 32, height: 32)
            if fistRect.intersects(hazardTargetView.frame) {
                hazardActive = false
                hazardTargetView.alpha = 0.2
                hitFlashTimer = 0.15
            }
        }

        if hazardActive {
            let body = CGRect(x: playerPos.x - 20, y: playerPos.y - 80, width: 40, height: 76)
            if body.intersects(hazardTargetView.frame.insetBy(dx: 4, dy: 4)) {
                startInflate()
            }
        }
    }

    private func updateInflate(dt: CGFloat) {
        inflateTimer += dt
        let t = min(1, inflateTimer / fullHeightInflateDuration)
        playerVel.x *= max(0, 1 - dt * 6)
        playerVel.y = -80
        playerPos.x += playerVel.x * dt
        playerPos.x = min(max(playerPos.x, 24), worldWidth - 24)
        playerPos.y += playerVel.y * dt
        playerPos.y = max(playerPos.y, 118)
        if t >= 1 {
            becomeBall()
        }
    }

    private func updateDeadBall(dt: CGFloat) {
        playerVel.y += gravity * dt
        let prevBottom = playerPos.y
        playerPos.x += playerVel.x * dt
        playerPos.x = min(max(playerPos.x, ballRadius), worldWidth - ballRadius)
        playerPos.y += playerVel.y * dt

        isGrounded = false
        if playerVel.y >= 0,
           let surface = landingSurface(prevBottom: prevBottom, newBottom: playerPos.y,
                                        centerX: playerPos.x, halfWidth: ballRadius * 0.8) {
            playerPos.y = surface
            if playerVel.y > 90 {
                playerVel.y = -playerVel.y * 0.62
                playerVel.x *= 0.9
            } else {
                playerVel.y = 0
                isGrounded = true
            }
        }

        if isGrounded {
            playerVel.x *= max(0, 1 - dt * 1.5)
        }
        if (playerPos.x <= ballRadius && playerVel.x < 0) ||
           (playerPos.x >= worldWidth - ballRadius && playerVel.x > 0) {
            playerVel.x = -playerVel.x * 0.5
        }
        ballAngle += playerVel.x * dt / ballRadius
    }

    // MARK: - Camera

    private func updateCamera(dt: CGFloat) {
        let viewW = view.bounds.width
        let maxOffset = max(0, worldWidth - viewW)
        let target = min(max(playerPos.x - viewW * 0.45, 0), maxOffset)
        cameraOffsetX += (target - cameraOffsetX) * min(1, dt * 8)
        cameraOffsetX = min(max(cameraOffsetX, 0), maxOffset)
        let scale = UIScreen.main.scale
        let snapped = (cameraOffsetX * scale).rounded() / scale
        worldContainer.frame = CGRect(x: -snapped, y: 0, width: worldWidth, height: view.bounds.height)
    }

    // MARK: - Rig

    private func updateRig(dt: CGFloat) {
        let dir: CGFloat = facingRight ? 1 : -1

        if isDeadBall {
            deathBallView.center = CGPoint(x: playerPos.x, y: playerPos.y - ballRadius)
            deathBallView.transform = CGAffineTransform(rotationAngle: ballAngle)
            return
        }

        let run: CGFloat = isGrounded ? min(1, abs(playerVel.x) / moveSpeed) : 0
        if run > 0.05 {
            animPhase += dt * (8 + 10 * run)
            if animPhase > .pi * 2 { animPhase -= .pi * 2 }
        }
        if isGliding {
            glidePhase += dt * 55
            if glidePhase > .pi * 2 { glidePhase = glidePhase.truncatingRemainder(dividingBy: .pi * 2) }
        }

        var scale: CGFloat = 1
        var ease: CGFloat = 0
        if isInflatingFullHeight {
            let t = min(1, inflateTimer / fullHeightInflateDuration)
            ease = t * t * (3 - 2 * t)
            scale = 1 + (inflateMaxScale - 1) * ease
        }

        characterRigView.center = CGPoint(x: playerPos.x, y: playerPos.y - playerSize.height / 2)
        characterRigView.transform = CGAffineTransform(scaleX: scale, y: scale)
        characterRigView.alpha = hitFlashTimer > 0 ? (sin(hitFlashTimer * 80) > 0 ? 1 : 0.35) : 1

        let cx = playerSize.width / 2
        let cy = playerSize.height / 2
        let flip = CGAffineTransform(scaleX: dir, y: 1)
        let bob: CGFloat = -abs(sin(animPhase)) * 2.5 * run

        torsoView.center = CGPoint(x: cx, y: cy + bob)
        torsoView.transform = flip

        let headCenter = CGPoint(x: cx, y: cy - 26 + bob)
        headView.center = headCenter
        headView.transform = flip

        eyesView.center = CGPoint(x: headCenter.x + 4 * dir, y: headCenter.y + 2)
        eyesView.transform = flip

        hairView.center = CGPoint(x: headCenter.x, y: headCenter.y - 14)
        var hairScaleX = dir
        if isGliding {
            hairScaleX = dir * (0.15 + 0.85 * sin(glidePhase))
        }
        hairView.transform = CGAffineTransform(scaleX: hairScaleX, y: 1)

        var frontHandX = 22 * dir
        var backHandX = -22 * dir
        var frontHandY: CGFloat = 6
        var backHandY: CGFloat = 6

        if isGliding {
            frontHandX = 28 * dir
            backHandX = -28 * dir
            frontHandY = -4
            backHandY = -4
        } else if !isGrounded {
            frontHandY = -2
            backHandY = -2
        } else {
            frontHandX += sin(animPhase) * 8 * run * dir
            backHandX += sin(animPhase + .pi) * 8 * run * dir
            frontHandY += sin(animPhase) * 5 * run
            backHandY += sin(animPhase + .pi) * 5 * run
        }
        if attackTimer > 0 {
            frontHandX = dir * (22 + 75 * attackProgress())
            frontHandY = 6
        }

        frontHandView.center = CGPoint(x: cx + frontHandX, y: cy + frontHandY + bob)
        frontHandView.transform = flip
        backHandView.center = CGPoint(x: cx + backHandX, y: cy + backHandY + bob)
        backHandView.transform = flip

        var frontFootDX: CGFloat = 9 * dir
        var backFootDX: CGFloat = -9 * dir
        var frontFootDY: CGFloat = 0
        var backFootDY: CGFloat = 0

        if !isGrounded {
            frontFootDX += 5 * dir
            backFootDX -= 3 * dir
            frontFootDY = isGliding ? -6 : -9
            backFootDY = isGliding ? -6 : -9
        } else {
            frontFootDX += cos(animPhase) * 10 * run * dir
            backFootDX += cos(animPhase + .pi) * 10 * run * dir
            frontFootDY = -max(0, sin(animPhase)) * 7 * run
            backFootDY = -max(0, sin(animPhase + .pi)) * 7 * run
        }

        let footY = cy + 34
        frontFootView.center = CGPoint(x: cx + frontFootDX, y: footY + frontFootDY)
        frontFootView.transform = flip
        backFootView.center = CGPoint(x: cx + backFootDX, y: footY + backFootDY)
        backFootView.transform = flip

        if isInflatingFullHeight {
            fullHeightInflateView.isHidden = false
            fullHeightInflateView.bounds = CGRect(x: 0, y: 0,
                                                  width: playerSize.width * scale * 1.15,
                                                  height: playerSize.height * scale * 1.15)
            fullHeightInflateView.center = characterRigView.center
            fullHeightInflateView.alpha = 0.25 + 0.45 * ease
        } else {
            fullHeightInflateView.isHidden = true
        }

        if attackTimer > 0 && !isInflatingFullHeight {
            attackSpriteView.isHidden = false
            attackSpriteView.center = fistWorldCenter()
            attackSpriteView.transform = CGAffineTransform(scaleX: dir, y: 1)
        } else {
            attackSpriteView.isHidden = true
        }
    }

    private func updateStatus() {
        let text: String
        if isDeadBall {
            text = "Ball\nTap Reset"
        } else if isInflatingFullHeight {
            text = "Inflating!"
        } else if attackTimer > 0 {
            text = "Attack"
        } else if isGliding {
            text = "Gliding"
        } else if !isGrounded {
            text = "Jump"
        } else if abs(playerVel.x) > 20 {
            text = "Run"
        } else {
            text = "Ready"
        }
        if text != lastStatusText {
            lastStatusText = text
            statusLabel.text = text
        }
    }
}

private final class DisplayLinkProxy: NSObject {
    weak var target: ViewController?

    init(target: ViewController) {
        self.target = target
        super.init()
    }

    @objc func tick(_ link: CADisplayLink) {
        target?.step(link)
    }
}
