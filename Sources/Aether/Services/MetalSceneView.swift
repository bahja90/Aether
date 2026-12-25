import AppKit
import AVFoundation
import MetalKit
import simd

/// Metal scene renderer for still images: atmosphere layers, Living Scenes depth tilt,
/// the cursor trail with sparks, and the desktop clock.
///
/// Frames are drawn only when something changes (pointer, clock, an animated layer), so a
/// living still costs almost nothing while the mouse rests. Time advances only while playing.
final class MetalSceneView: MTKView {
    /// Longest side of a depth map texture, in pixels (#43).
    nonisolated static let depthTextureMaximum = 2048

    private var sceneRenderer: SceneRenderer?
    private let imageURL: URL?
    /// A transparent effects layer over a video wallpaper (no picture of its own).
    let isOverlay: Bool
    var frameRateLimit = 0 { didSet { refreshFrameRate() } }

    /// Desktop windows show the cursor trail and the clock; previews only tilt with the pointer.
    var isDesktop = false { didSet { sceneRenderer?.isDesktop = isDesktop; updateClockTicker() } }
    /// Draws the clock in a preview (Studio); desktops always draw it when it is on.
    var showsClock = false { didSet { if showsClock != oldValue { sceneRenderer?.showsClock = showsClock; sceneRenderer?.resetClock(); requestRedraw(); updateClockTicker() } } }
    var living = LivingSceneSettings() { didSet { if living != oldValue || !livingApplied { applyLiving(oldValue); updateClockTicker() } } }
    /// Per-wallpaper depth switch (Settings can turn depth off for one wallpaper).
    var depthAllowed = true { didSet { if depthAllowed != oldValue { applyLiving(nil) } } }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didChangeScreenNotification, object: nil)
        center.removeObserver(self, name: NSApplication.didChangeScreenParametersNotification, object: nil)
        if let window {
            center.addObserver(self, selector: #selector(screenDidChange(_:)),
                               name: NSWindow.didChangeScreenNotification, object: window)
            center.addObserver(self, selector: #selector(screenDidChange(_:)),
                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        }
        refreshFrameRate()
        sceneRenderer?.invalidate()
        updateClockTicker()
    }

    @objc private func screenDidChange(_ notification: Notification) {
        refreshFrameRate()
        sceneRenderer?.invalidate()
    }

    private func refreshFrameRate() {
        let maximum = window?.screen?.maximumFramesPerSecond ?? 60
        preferredFramesPerSecond = AppPreferences.sceneFrameRate(limit: frameRateLimit, displayMaximum: maximum)
    }

    deinit { NotificationCenter.default.removeObserver(self) }
    var crop: CropPosition = .center { didSet { sceneRenderer?.crop = crop; requestRedraw() } }
    var layers: [SceneLayer] = [] { didSet { sceneRenderer?.layers = layers; requestRedraw() } }
    /// The person's colours for the picture (0.67); effects, the clock and the trail keep theirs.
    var look: ColorLook? { didSet { if look != oldValue { sceneRenderer?.lookRows = look?.matrix ?? ColorLook.neutralMatrix; requestRedraw() } } }

    /// Water rings spread from a click on the desktop (0.67). `point` is in screen coordinates.
    func addClickRipple(atScreen point: CGPoint) {
        guard !isPaused, let window, bounds.width > 0, bounds.height > 0 else { return }
        let local = convert(window.convertPoint(fromScreen: point), from: nil)
        guard bounds.contains(local) else { return }
        sceneRenderer?.addClickRipple(SIMD2(Float(local.x / bounds.width), Float(1 - local.y / bounds.height)))
        requestRedraw()
    }
    var speed: Float = 1 {
        didSet { sceneRenderer?.speed = speed }
    }

    /// `previewMaxPixel` limits the picture's texture for in-app previews (the details panel,
    /// Studio), so a preview of a 5504×3072 wallpaper doesn't keep a full-size copy in memory.
    /// Since 0.64.4 the desktop passes the size its display needs (`desktopPixelLimit`), keeping
    /// the picture's own colours; nil keeps the file's full resolution.
    /// `prepared` is the picture already decoded at `previewMaxPixel` (0.65.4, see PreparedWallpapers).
    init(url: URL, effect: SceneEffect, mode: WallpaperScalingMode, previewMaxPixel: Int? = nil,
         keepsColorSpace: Bool = false, prepared: CGImage? = nil) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw SceneFailure.unavailable }
        imageURL = url
        isOverlay = false
        super.init(frame: .zero, device: device)
        colorPixelFormat = .bgra8Unorm
        framebufferOnly = true
        Self.limitDrawables(self)
        refreshFrameRate()
        enableSetNeedsDisplay = false
        let renderer = try SceneRenderer(device: device, url: url, effect: effect, mode: mode,
                                         maxPixel: previewMaxPixel, keepsColorSpace: keepsColorSpace, prepared: prepared)
        sceneRenderer = renderer
        delegate = renderer
    }

    /// Effects drawn over a video: cursor trail, sparks, pointer light, clock and the particle
    /// effects (picture effects such as ripple need a still image and are skipped).
    private init(overlayOn device: MTLDevice) throws {
        imageURL = nil
        isOverlay = true
        super.init(frame: .zero, device: device)
        colorPixelFormat = .bgra8Unorm
        framebufferOnly = true
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
        Self.limitDrawables(self)
        refreshFrameRate()
        enableSetNeedsDisplay = false
        let renderer = try SceneRenderer(device: device, url: nil, effect: .none, mode: .fill)
        sceneRenderer = renderer
        delegate = renderer
    }

    /// A wallpaper draws only when something changes, so two frame buffers are enough
    /// (the default three cost one more full-screen buffer per display, about 22 MB on a MacBook).
    private static func limitDrawables(_ view: MTKView) {
        (view.layer as? CAMetalLayer)?.maximumDrawableCount = 2
    }

    /// The long side, in pixels, a picture needs to cover a display of `screenPixels`: Fill keeps
    /// the covering size, Fit the fitting size, plus 8% so the depth tilt never shows soft edges.
    /// nil when the file is already no larger than that (0.64.4: a 5504×3072 picture on a
    /// 2940×1912 MacBook display needs 3706 px instead of 5504 px, less than half the memory).
    nonisolated static func desktopPixelLimit(imageSize: CGSize, screenPixels: CGSize, mode: WallpaperScalingMode) -> Int? {
        guard imageSize.width > 0, imageSize.height > 0, screenPixels.width > 0, screenPixels.height > 0 else { return nil }
        let x = screenPixels.width / imageSize.width, y = screenPixels.height / imageSize.height
        let scale = (mode == .fill ? max(x, y) : min(x, y)) * 1.08
        guard scale < 1 else { return nil }
        return Int((max(imageSize.width, imageSize.height) * scale).rounded(.up))
    }

    static func makeOverlay() -> MetalSceneView? {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        return try? MetalSceneView(overlayOn: device)
    }

    override var isOpaque: Bool { !isOverlay }

    required init(coder: NSCoder) {
        imageURL = nil
        isOverlay = false
        super.init(frame: .zero, device: MTLCreateSystemDefaultDevice())
    }

    func setPlaying(_ playing: Bool) {
        if isPaused == playing { sceneRenderer?.lastFrame = nil }
        isPaused = !playing
        // A paused view must still redraw when it is resized or its depth map arrives;
        // otherwise a preview created before layout stays black.
        enableSetNeedsDisplay = !playing
        sceneRenderer?.invalidate()
        if !playing {
            sceneRenderer?.clearInteraction()
            requestRedraw()
        }
        updateClockTicker()
    }

    /// 0.64.5: a paused wallpaper (on battery, covered, or paused by hand) still shows the right
    /// time. While paused with the clock on, the view draws once each time the clock's text can
    /// change: at every new minute, or every second when the clock shows seconds.
    private var clockTicker: Timer?

    private func updateClockTicker() {
        clockTicker?.invalidate()
        clockTicker = nil
        guard isPaused, window != nil, isDesktop || showsClock, living.clock.isEnabled else { return }
        let step: TimeInterval = living.clock.showsSeconds ? 1 : 60
        let fire = Date(timeIntervalSince1970: Self.nextClockChange(after: Date().timeIntervalSince1970, step: step))
        let timer = Timer(fire: fire, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.requestRedraw()
                self?.updateClockTicker()
            }
        }
        timer.tolerance = step > 1 ? 0.3 : 0.05
        RunLoop.main.add(timer, forMode: .common)
        clockTicker = timer
    }

    /// The moment just after the clock's next change (a whole minute or second).
    nonisolated static func nextClockChange(after time: TimeInterval, step: TimeInterval) -> TimeInterval {
        (floor(time / step) + 1) * step + 0.05
    }

    /// Draws once more while paused (a running view picks changes up on its next frame).
    func requestRedraw() {
        sceneRenderer?.invalidate()
        guard isPaused else { return }
        needsDisplay = true
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        requestRedraw()
    }

    private var depthRequested = false
    private var livingApplied = false

    private func applyLiving(_ old: LivingSceneSettings?) {
        guard let renderer = sceneRenderer else { return }
        livingApplied = true
        renderer.living = living
        renderer.depthActive = living.depthEnabled && depthAllowed && !isOverlay
        if renderer.depthActive, !depthRequested, let url = imageURL {
            depthRequested = true
            Task { @MainActor [weak self] in
                guard let map = await DepthMapService.shared.depthMap(for: url) else { return }
                self?.sceneRenderer?.loadDepth(from: map)
                self?.requestRedraw()
            }
        }
        if old?.clock != living.clock { renderer.resetClock() }
        if !living.trailEnabled || !living.clickRipples { renderer.clearInteraction() }
        requestRedraw()
    }
}

private enum SceneFailure: Error { case unavailable }

enum PreviewTexture {
    /// Draws a picture into plain RGBA bytes and uploads them as an rgba8Unorm texture.
    /// ImageIO thumbnails are often stored BGRA (alpha first, little-endian); MTKTextureLoader
    /// can keep that byte order in an RGBA texture, which swaps red and blue (0.63 (57) showed
    /// orange wallpapers blue in previews). Drawing first makes the byte order explicit.
    /// `keepsColorSpace` keeps the picture's own colour space (the desktop, matching how the full
    /// file was always uploaded); previews convert to sRGB.
    static func rgba(from image: CGImage, device: MTLDevice, keepsColorSpace: Bool = false) -> MTLTexture? {
        let width = image.width, height = image.height
        let own = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
        guard width > 0, height > 0, let space = (keepsColorSpace ? own : nil) ?? CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                                              | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,
                                                                  width: width, height: height, mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        pixels.withUnsafeBytes { buffer in
            texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                            withBytes: buffer.baseAddress!, bytesPerRow: bytesPerRow)
        }
        return texture
    }
}

private final class SceneRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let trailPipeline: MTLRenderPipelineState
    private let sparkPipeline: MTLRenderPipelineState
    private let texture: MTLTexture
    private let fallbackTexture: MTLTexture
    /// One slice per effect layer: where that effect shows (SceneMask), white when unmasked.
    private let maskTexture: MTLTexture
    private var maskKey: [SceneMask?] = []
    private var depthTexture: MTLTexture?
    private var clockTexture: MTLTexture?
    private var clockRect = CGRect.zero
    private var clockLines: ClockFace.Lines?
    private var clockSecond = -1
    private var clockKey = ""
    private let effect: SceneEffect
    var layers: [SceneLayer]?
    private let mode: WallpaperScalingMode
    private var time: Float = 0
    var lastFrame: TimeInterval?
    var speed: Float = 1
    var crop: CropPosition = .center
    var living = LivingSceneSettings()
    var depthActive = false
    var isDesktop = false
    var showsClock = false

    private var tilt = TiltFollower()
    private var trail = CursorTrail()
    private var sparks = SparkField()
    private var lastPointer: SIMD2<Float>?
    private var lastPointerTime: Double = 0
    private var needsFrame = true
    private var depthBlend: Float = 0
    private var lastDrawableSize = CGSize.zero
    private var pointerUV = SIMD2<Float>(0.5, 0.5)
    private var pointerLightOn = false
    var lookRows = ColorLook.neutralMatrix
    private var clickRipples = ClickRipples()
    private let overlay: Bool

    init(device: MTLDevice, url: URL?, effect: SceneEffect, mode: WallpaperScalingMode, maxPixel: Int? = nil,
         keepsColorSpace: Bool = false, prepared: CGImage? = nil) throws {
        guard let queue = device.makeCommandQueue() else { throw SceneFailure.unavailable }
        self.device = device
        self.queue = queue
        self.effect = effect
        self.mode = mode
        overlay = url == nil
        let pipelines = try Self.pipelines(for: device)
        pipeline = pipelines.scene
        trailPipeline = pipelines.trail
        sparkPipeline = pipelines.spark
        // A 1×1 placeholder keeps the shader's texture slots valid when there is no depth map or clock.
        let placeholder = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        placeholder.usage = .shaderRead
        guard let fallback = device.makeTexture(descriptor: placeholder) else { throw SceneFailure.unavailable }
        var pixel: [UInt8] = [128, 128, 128, 0]
        fallback.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &pixel, bytesPerRow: 4)
        fallbackTexture = fallback
        let maskDescriptor = MTLTextureDescriptor()
        maskDescriptor.textureType = .type2DArray
        maskDescriptor.pixelFormat = .r8Unorm
        maskDescriptor.width = SceneMask.columns
        maskDescriptor.height = SceneMask.rows
        maskDescriptor.arrayLength = SceneLayer.limit
        maskDescriptor.usage = .shaderRead
        guard let masks = device.makeTexture(descriptor: maskDescriptor) else { throw SceneFailure.unavailable }
        maskTexture = masks
        if let url {
            let loader = MTKTextureLoader(device: device)
            let options: [MTKTextureLoader.Option: Any] = [
                .SRGB: false, .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue)
            ]
            if let maxPixel, let small = prepared ?? PreviewImageCache.downsample(url: url, maxPixel: maxPixel),
               let rgba = PreviewTexture.rgba(from: small, device: device, keepsColorSpace: keepsColorSpace) {
                texture = rgba
            } else {
                texture = try loader.newTexture(URL: url, options: options)
            }
        } else {
            texture = fallback
        }
        super.init()
        uploadMasks([])
    }

    /// The layers drawn now, in shader order (the shader's layer index is the index here).
    private var activeLayers: [SceneLayer] {
        Array((layers ?? (effect == .fog ? [SceneLayer(kind: .fog, intensity: 1)] :
            effect == .embers ? [SceneLayer(kind: .embers, intensity: 1)] : []))
            .filter { $0.isEnabled && !(overlay && $0.kind.needsPicture) }.prefix(SceneLayer.limit))
    }

    /// Uploads each active layer's mask into its slice; unmasked slices are white.
    private func uploadMasks(_ active: [SceneLayer]) {
        let key = (0..<SceneLayer.limit).map { index in index < active.count ? active[index].mask : nil }
        guard key != maskKey || maskKey.isEmpty else { return }
        maskKey = key
        for (slice, mask) in key.enumerated() {
            let bytes = (mask ?? .everywhere).bytes
            bytes.withUnsafeBytes { buffer in
                guard let address = buffer.baseAddress else { return }
                maskTexture.replace(region: MTLRegionMake2D(0, 0, SceneMask.columns, SceneMask.rows), mipmapLevel: 0,
                                    slice: slice, withBytes: address, bytesPerRow: SceneMask.columns,
                                    bytesPerImage: SceneMask.cellCount)
            }
        }
    }

    func addClickRipple(_ position: SIMD2<Float>) {
        clickRipples.add(position, at: ProcessInfo.processInfo.systemUptime)
        needsFrame = true
    }

    /// The shader's constant buffer: aligned float4 values, indices 0…12, then the colour look
    /// (13…15) and the water rings from clicks (16…19).
    private func sceneUniforms(time: Float, drawableSize: CGSize, active: [SceneLayer], audio: Float, bands: [Float],
                               tilt: SIMD2<Float>, depthStrength: Float, clockOn: Bool,
                               pointer: SIMD2<Float>, pointerOn: Bool,
                               ripples: [SIMD4<Float>] = ClickRipples.none) -> [SIMD4<Float>] {
        var uniforms: [SIMD4<Float>] = [
            SIMD4(time, Float(drawableSize.width), Float(drawableSize.height), effect.shaderIndex),
            SIMD4(Float(texture.width), Float(texture.height), mode == .fill ? 1 : 0, overlay ? 1 : 0),
            SIMD4(Float(crop.horizontal), Float(crop.vertical), Float(active.count), audio)
        ]
        uniforms += active.map { SIMD4($0.kind.shaderIndex, $0.safeIntensity, $0.safeSpeed, $0.reactsToAudio ? 1 : 0) }
        while uniforms.count < 3 + SceneLayer.limit { uniforms.append(.zero) }
        uniforms.append(SIMD4(tilt.x, tilt.y, depthTexture == nil ? 0 : depthStrength, depthTexture == nil ? 0 : 1))
        uniforms.append(SIMD4(Float(clockRect.minX), Float(clockRect.minY), Float(clockRect.width), Float(clockRect.height)))
        uniforms.append(SIMD4(clockOn ? 1 : 0, 0.62, living.clock.behindSubject ? 1 : 0, 0.5))
        uniforms.append(SIMD4(pointer.x, pointer.y, pointerOn ? 1 : 0, 0))
        var b = Array(bands.prefix(AudioBands.count))
        while b.count < AudioBands.count { b.append(0) }
        uniforms.append(SIMD4(b[0], b[1], b[2], b[3]))
        uniforms.append(SIMD4(b[4], b[5], b[6], b[7]))
        uniforms += lookRows
        uniforms += ripples
        return uniforms
    }

    /// Draws one frame of the picture and its effects into `target` (bgra8Unorm) without a
    /// window: no pointer, tilt, clock or trail. Used to record a Scene's preview clip.
    func renderOffscreen(into target: MTLTexture, time: Float) -> Bool {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        guard let command = queue.makeCommandBuffer(),
              let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return false }
        let active = activeLayers
        uploadMasks(active)
        // A made-up, gently moving sound so a visualiser in the clip moves.
        let bands = (0..<AudioBands.count).map { index in
            Float(0.35 + 0.3 * sin(Double(time) * 2.1 + Double(index) * 0.9))
        }
        var uniforms = sceneUniforms(time: time, drawableSize: CGSize(width: target.width, height: target.height),
                                     active: active, audio: 0.3, bands: bands, tilt: .zero, depthStrength: 0,
                                     clockOn: false, pointer: SIMD2(0.5, 0.5), pointerOn: false)
        encoder.setRenderPipelineState(pipeline)
        uniforms.withUnsafeMutableBytes { bytes in
            if let address = bytes.baseAddress { encoder.setFragmentBytes(address, length: bytes.count, index: 0) }
        }
        encoder.setFragmentTexture(texture, index: 0)
        encoder.setFragmentTexture(fallbackTexture, index: 1)
        encoder.setFragmentTexture(fallbackTexture, index: 2)
        encoder.setFragmentTexture(maskTexture, index: 3)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        command.commit()
        command.waitUntilCompleted()
        return command.status == .completed
    }

    /// Size of the loaded picture, in pixels.
    var pictureSize: CGSize { CGSize(width: texture.width, height: texture.height) }

    /// The shader is compiled once per device and shared by every scene view (0.64.4). Before,
    /// each new view compiled it from source on the main thread, which froze the app briefly on
    /// every wallpaper change and every time the details panel opened.
    private struct Pipelines { let scene: MTLRenderPipelineState; let trail: MTLRenderPipelineState; let spark: MTLRenderPipelineState }
    private static let pipelineLock = NSLock()
    private static var cachedPipelines: (device: ObjectIdentifier, value: Pipelines)?

    private static func pipelines(for device: MTLDevice) throws -> Pipelines {
        pipelineLock.lock(); defer { pipelineLock.unlock() }
        if let cached = cachedPipelines, cached.device == ObjectIdentifier(device) { return cached.value }
        let library = try device.makeLibrary(source: shader, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "sceneVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "sceneFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        let value = Pipelines(scene: try device.makeRenderPipelineState(descriptor: descriptor),
                              trail: try additivePipeline(device: device, library: library, vertex: "trailVertex", fragment: "trailFragment"),
                              spark: try additivePipeline(device: device, library: library, vertex: "sparkVertex", fragment: "sparkFragment"))
        cachedPipelines = (ObjectIdentifier(device), value)
        return value
    }

    private static func additivePipeline(device: MTLDevice, library: MTLLibrary, vertex: String, fragment: String) throws -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: vertex)
        descriptor.fragmentFunction = library.makeFunction(name: fragment)
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = .bgra8Unorm
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .add
        attachment.alphaBlendOperation = .add
        attachment.sourceRGBBlendFactor = .one
        attachment.destinationRGBBlendFactor = .one
        // Over a video the light needs opacity to show; on a picture opacity is already full.
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationAlphaBlendFactor = .one
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    func invalidate() { needsFrame = true }

    func clearInteraction() {
        trail.clear()
        sparks.clear()
        clickRipples.clear()
        lastPointer = nil
    }

    func resetClock() {
        clockKey = ""
        clockSecond = -1
        clockTexture = nil
    }

    /// Loads the 8-bit depth map into a single-channel texture (read from the red channel in the shader).
    func loadDepth(from url: URL) {
        // Depth is smooth (the model works at about 518 px), so 2048 px is plenty and keeps the
        // texture at a quarter of the 4096 px one (#43).
        guard let image = DepthMapService.loadImage(url, maximum: MetalSceneView.depthTextureMaximum),
              let gray = DepthMapService.toGray(image),
              let data = gray.dataProvider?.data as Data? else { return }
        let width = gray.width, height = gray.height, rowBytes = gray.bytesPerRow
        guard data.count >= rowBytes * height else { return }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor) else { return }
        data.withUnsafeBytes { bytes in
            if let base = bytes.baseAddress {
                texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: base, bytesPerRow: rowBytes)
            }
        }
        depthTexture = texture
        needsFrame = true
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        needsFrame = true
        resetClock()
    }

    // MARK: Per-frame state

    /// Advances tilt, trail and sparks from the pointer position (view points, y up).
    /// Returns true when a new frame is needed.
    private func advanceInteraction(local: CGPoint?, size: CGSize, drawableSize: CGSize,
                                    reduceMotion: Bool, now: Double, dt: Float) -> Bool {
        var changed = false
        guard size.width > 0, size.height > 0 else { return false }
        let wantsTilt = depthActive && depthTexture != nil && !reduceMotion
        if wantsTilt, let local {
            tilt.target = TiltFollower.normalized(x: Float(local.x), y: Float(local.y),
                                                  width: Float(size.width), height: Float(size.height))
        } else if !wantsTilt {
            tilt.target = .zero
        }
        if tilt.step(dt: dt) { changed = true }
        // Fade depth in when the map arrives instead of popping.
        let targetBlend: Float = wantsTilt ? 1 : 0
        if abs(depthBlend - targetBlend) > 0.001 {
            depthBlend += (targetBlend - depthBlend) * (1 - exp(-dt * 4))
            if abs(depthBlend - targetBlend) <= 0.001 { depthBlend = targetBlend }
            changed = true
        }

        if isDesktop, living.trailEnabled, !reduceMotion {
            let scale = Float(drawableSize.width / size.width)
            if let local, local.x >= 0, local.y >= 0, local.x <= size.width, local.y <= size.height {
                let pixel = SIMD2(Float(local.x) * scale, Float(size.height - local.y) * scale)
                if let lastPointer, now > lastPointerTime {
                    let velocity = (pixel - lastPointer) / Float(now - lastPointerTime)
                    if simd_length(pixel - lastPointer) > 0.5 {
                        trail.add(pixel, at: now)
                        sparks.emit(at: pixel, pointerVelocity: velocity, scale: scale, dt: dt)
                        changed = true
                    }
                } else {
                    trail.add(pixel, at: now)
                }
                lastPointer = pixel
                lastPointerTime = now
            } else {
                lastPointer = nil
            }
            let wasAlive = trail.isAlive || sparks.isAlive
            trail.prune(now: now)
            sparks.update(dt: dt)
            if wasAlive { changed = true }
        }
        return changed
    }

    /// Re-renders the clock image when its text changes (once a minute, or every second).
    private func refreshClock(size: CGSize, drawableSize: CGSize, insets: NSEdgeInsets) -> Bool {
        guard isDesktop || showsClock, living.clock.isEnabled else {
            if clockTexture != nil { clockTexture = nil; return true }
            return false
        }
        let now = Date()
        let second = Int(now.timeIntervalSince1970)
        guard second != clockSecond else { return false }
        clockSecond = second
        let lines = ClockFace.lines(for: now, settings: living.clock, nextEvent: CalendarLineBus.shared.next)
        let key = "\(lines.time)|\(lines.date ?? "")|\(lines.greeting ?? "")|\(lines.event ?? "")|\(drawableSize.width)x\(drawableSize.height)"
        guard key != clockKey else { return false }
        clockKey = key
        clockLines = lines
        let scale = size.width > 0 ? drawableSize.width / size.width : 2
        guard let rendered = ClockFace.render(lines, settings: living.clock, pointHeight: size.height, scale: scale) else {
            clockTexture = nil
            return true
        }
        let (image, pointSize) = rendered
        clockRect = ClockFace.frame(for: living.clock.placement, clockSize: pointSize, viewSize: size, insets: insets)
        clockTexture = try? MTKTextureLoader(device: device).newTexture(cgImage: image, options: [
            .SRGB: false, .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue)
        ])
        return true
    }

    func draw(in view: MTKView) {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = lastFrame.map { now - $0 } ?? 0
        let dt = Float(min(max(elapsed, 0), 0.1))
        if lastFrame != nil { time += SceneFrameTiming.animationStep(elapsed: elapsed, speed: speed) }
        lastFrame = now
        let activeLayers = self.activeLayers

        // Read everything from AppKit here, then work with plain values.
        let boundsSize = view.bounds.size
        let drawableSize = view.drawableSize
        let paused = view.isPaused
        var pointer: CGPoint?
        var insets = NSEdgeInsets()
        if let window = view.window {
            pointer = view.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
            if isDesktop, let screen = window.screen {
                let frame = screen.frame, visible = screen.visibleFrame
                // A hidden menu bar still reserves the notch area via safeAreaInsets.
                insets = NSEdgeInsets(top: max(frame.maxY - visible.maxY, screen.safeAreaInsets.top),
                                      left: visible.minX - frame.minX,
                                      bottom: visible.minY - frame.minY,
                                      right: frame.maxX - visible.maxX)
            }
        }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        var wantsFrame = needsFrame || !activeLayers.isEmpty || paused
        if drawableSize != lastDrawableSize { lastDrawableSize = drawableSize; wantsFrame = true }
        if !paused, advanceInteraction(local: pointer, size: boundsSize, drawableSize: drawableSize,
                                       reduceMotion: reduceMotion, now: now, dt: dt) {
            wantsFrame = true
        }
        if paused { tilt = TiltFollower() }
        if refreshClock(size: boundsSize, drawableSize: drawableSize, insets: insets) { wantsFrame = true }
        // Pointer light: a soft spotlight that follows the pointer over the desktop.
        let lightWanted = isDesktop && living.pointerLight && !reduceMotion && !paused
        if let pointer, lightWanted, boundsSize.width > 0, boundsSize.height > 0,
           pointer.x >= 0, pointer.y >= 0, pointer.x <= boundsSize.width, pointer.y <= boundsSize.height {
            let uv = SIMD2(Float(pointer.x / boundsSize.width), Float(1 - pointer.y / boundsSize.height))
            if !pointerLightOn || simd_distance(uv, pointerUV) > 0.0005 { wantsFrame = true }
            pointerUV = uv
            pointerLightOn = true
        } else if pointerLightOn {
            pointerLightOn = false
            wantsFrame = true
        }
        // Rings move until they fade; the frame after the last one clears them.
        if clickRipples.advance(now: now) { wantsFrame = true }
        guard wantsFrame else { return }

        guard let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let command = queue.makeCommandBuffer(),
              let encoder = command.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        needsFrame = false
        let audio = AudioLevelBus.shared.level
        let strength = living.safeDepthStrength * depthBlend
        uploadMasks(activeLayers)
        var uniforms = sceneUniforms(time: time, drawableSize: drawableSize, active: activeLayers, audio: audio,
                                     bands: AudioLevelBus.shared.bands, tilt: tilt.current, depthStrength: strength,
                                     clockOn: clockTexture != nil, pointer: pointerUV, pointerOn: pointerLightOn,
                                     ripples: clickRipples.uniforms(now: now))
        encoder.setRenderPipelineState(pipeline)
        uniforms.withUnsafeMutableBytes { bytes in
            if let address = bytes.baseAddress {
                encoder.setFragmentBytes(address, length: bytes.count, index: 0)
            }
        }
        encoder.setFragmentTexture(texture, index: 0)
        encoder.setFragmentTexture(depthTexture ?? fallbackTexture, index: 1)
        encoder.setFragmentTexture(clockTexture ?? fallbackTexture, index: 2)
        encoder.setFragmentTexture(maskTexture, index: 3)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        if isDesktop, living.trailEnabled {
            let pixels = SIMD2(Float(drawableSize.width), Float(drawableSize.height))
            let scale = boundsSize.width > 0 ? Float(drawableSize.width / boundsSize.width) : 2
            var palette = living.trailStyle.colors.map { SIMD4($0.x, $0.y, $0.z, 1) }
            let strip = trail.stripVertices(now: now, drawable: pixels, width: 7 * scale)
            if strip.count >= 4, let buffer = device.makeBuffer(bytes: strip, length: MemoryLayout<SIMD4<Float>>.stride * strip.count) {
                encoder.setRenderPipelineState(trailPipeline)
                encoder.setVertexBuffer(buffer, offset: 0, index: 0)
                encoder.setFragmentBytes(&palette, length: MemoryLayout<SIMD4<Float>>.stride * palette.count, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: strip.count)
            }
            let points = sparks.vertices(drawable: pixels)
            if !points.isEmpty, let buffer = device.makeBuffer(bytes: points, length: MemoryLayout<SIMD4<Float>>.stride * points.count) {
                encoder.setRenderPipelineState(sparkPipeline)
                encoder.setVertexBuffer(buffer, offset: 0, index: 0)
                encoder.setFragmentBytes(&palette, length: MemoryLayout<SIMD4<Float>>.stride * palette.count, index: 0)
                encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: points.count / 2)
            }
        }
        encoder.endEncoding()
        command.present(drawable)
        command.commit()
    }

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Vertex { float4 position [[position]]; float2 uv; };
    vertex Vertex sceneVertex(uint id [[vertex_id]]) {
        float2 p = float2((id << 1) & 2, id & 2);
        Vertex v; v.position = float4(p * 2.0 - 1.0, 0, 1);
        v.uv = float2(p.x, 1.0-p.y); return v;
    }
    float hash(float2 p) { return fract(sin(dot(p,float2(127.1,311.7)))*43758.5453); }
    float noise(float2 p) {
        float2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
        return mix(mix(hash(i),hash(i+float2(1,0)),f.x),
                   mix(hash(i+float2(0,1)),hash(i+float2(1,1)),f.x),f.y);
    }
    // The person's colours: one matrix (u[13]…u[15]), the same as ColorLook and the video filter.
    float3 look(constant float4 *u, float3 c) {
        float4 v=float4(c,1.0);
        return clamp(float3(dot(u[13],v),dot(u[14],v),dot(u[15],v)),0.0,1.0);
    }
    // Premultiplied "over": with alpha 1 (a still picture) this is a plain mix.
    void blendOver(thread float3 &c, thread float &a, float3 col, float amount) {
        float k=clamp(amount,0.0,1.0);
        c=c*(1.0-k)+col*k;
        a=a*(1.0-k)+k;
    }
    fragment float4 sceneFragment(Vertex v [[stage_in]],
        constant float4 *u [[buffer(0)]], texture2d<float> image [[texture(0)]],
        texture2d<float> depth [[texture(1)]], texture2d<float> clock [[texture(2)]],
        texture2d_array<float> masks [[texture(3)]]) {
        constexpr sampler s(filter::linear, address::clamp_to_edge);
        float t=u[0].x, aspect=u[0].y/max(u[0].z,1.0);
        float source=u[1].x/max(u[1].y,1.0);
        float2 scale=float2(1);
        bool fill=u[1].z>0.5;
        if ((aspect>source)==fill) scale.y=source/aspect;
        else scale.x=aspect/source;
        // Living Scenes depth: u[7] = tilt.xy, strength, has depth.
        float4 dset=u[7];
        float strength=dset.z;
        float focus=u[9].w;
        // Pointer up is +y; screen v grows downward.
        float2 off=float2(dset.x,-dset.y)*strength*0.03;
        float zoom=1.0+strength*0.05;
        float2 screen=(v.uv-0.5)/zoom+0.5;
        float2 uv=fill ? screen*scale+(1.0-scale)*u[2].xy : (screen-0.5)*scale+0.5;
        float near=0.0;
        if(dset.w>0.5 && strength>0.0001) {
            float2 base=uv;
            float2 p=uv;
            for(int i=0;i<5;i++){ near=depth.sample(s,p).r; p=base+off*(near-focus); }
            uv=p;
        } else if(dset.w>0.5) {
            near=depth.sample(s,uv).r;
        }
        bool overlay=u[1].w>0.5;
        // Masks are painted on the picture, so they follow the picture, not the screen.
        float2 puv=clamp(uv,0.0,1.0);
        // Water rings from clicks: u[16]…u[19] = position (unit, top-left origin), age in seconds, on.
        float rings=0.0;
        for(int i=0;i<4;i++) {
          float4 ring=u[16+i];
          if(ring.w<0.5) continue;
          float2 d=(v.uv-ring.xy)*float2(aspect,1.0);
          float far=length(d);
          float front=far-ring.z*0.32;
          float fade=exp(-ring.z*2.4)*smoothstep(0.0,0.08,ring.z);
          float wave=sin(front*95.0)*exp(-front*front*420.0)*fade;
          rings+=wave;
          uv+=normalize(d+float2(0.00001))/float2(aspect,1.0)*wave*0.012;
        }
        if(fill) uv=clamp(uv,float2(0.0),float2(1.0));
        // Picture effects move where the image is read: water ripple, heat shimmer, sway.
        if(!overlay) {
          for(int layer=0; layer<int(u[2].z); layer++) {
            float4 st=u[3+layer];
            float lt=t*st.z+float(layer)*19.7;
            float k=st.y*(1.0+u[2].w*st.w*1.5)*masks.sample(s,puv,uint(layer)).r;
            if(st.x>8.5 && st.x<9.5) {
              float m=smoothstep(0.62,0.8,v.uv.y);
              uv.x+=sin(v.uv.y*140.0+lt*2.2)*0.0016*k*m;
              uv.y+=sin(v.uv.x*90.0+lt*1.7)*0.0011*k*m;
            } else if(st.x>9.5 && st.x<10.5) {
              float n1=noise(v.uv*float2(9.0,6.0)+float2(0.0,lt*0.35));
              float n2=noise(v.uv*float2(7.0,11.0)-float2(lt*0.28,0.0));
              uv+=float2(n1-0.5,n2-0.5)*0.0035*k;
            } else if(st.x>10.5 && st.x<11.5) {
              float top=pow(1.0-v.uv.y,2.0);
              uv.x+=sin(lt*0.9+v.uv.y*3.0)*0.005*k*top;
            }
          }
        }
        float3 color=float3(0.0);
        float alpha=0.0;
        if(!overlay) {
          if(any(uv<0.0)||any(uv>1.0)) return float4(0,0,0,1);
          color=look(u,image.sample(s,uv).rgb);
          alpha=1.0;
        }
        for(int layer=0; layer<int(u[2].z); layer++) {
          float4 settings=u[3+layer];
          float lt=t*settings.z+float(layer)*19.7;
          float strengthL=settings.y*(1.0+u[2].w*settings.w*1.5)*masks.sample(s,puv,uint(layer)).r;
          if(settings.x<1.5) {
            float n=noise(v.uv*float2(5,3)+float2(lt*0.025,0));
            n+=0.5*noise(v.uv*float2(11,7)-float2(lt*0.017,0));
            float fog=clamp((n-0.45)*0.20,0.0,0.16)*(0.3+0.7*v.uv.y);
            blendOver(color,alpha,float3(0.65,0.72,0.76),clamp(fog*strengthL,0.0,0.5));
          } else if(settings.x<2.5) {
            float2 q=v.uv*float2(40*aspect,40)+float2(lt*0.15,lt*0.7);
            float2 cell=floor(q); float2 f=fract(q)-0.5;
            float spark=smoothstep(0.12,0.0,length(f))*step(0.975,hash(cell));
            color+=float3(1.0,0.28,0.04)*spark*0.65*strengthL;
          } else if(settings.x<3.5) {
            float light=(0.5+0.5*sin(lt*0.5))*0.09*strengthL;
            color+=float3(0.35,0.55,1.0)*light*(1.0-length(v.uv-0.5));
          } else if(settings.x<4.5) {
            for(int k=0;k<3;k++) {
              float s=18.0+float(k)*13.0;
              float2 q=v.uv*float2(s*aspect,s)+float2(sin(lt*0.3+float(k)*2.1)*0.6,-lt*(0.5+0.25*float(k)));
              float2 cell=floor(q); float2 f=fract(q)-0.5;
              float h=hash(cell+float(k)*7.0);
              float flake=smoothstep(0.11-0.02*float(k),0.0,length(f-float2(h-0.5,0.0)*0.5))*step(0.82,h);
              blendOver(color,alpha,float3(0.97,0.98,1.0),flake*0.75*strengthL);
            }
          } else if(settings.x<5.5) {
            float2 q=v.uv*float2(70.0*aspect,7.0)+float2(v.uv.y*1.5,-lt*5.5);
            float2 cell=floor(q); float2 f=fract(q)-0.5;
            float h=hash(cell);
            float streak=smoothstep(0.045,0.0,abs(f.x-(h-0.5)*0.6))*smoothstep(0.5,0.1,abs(f.y))*step(0.8,h);
            blendOver(color,alpha,float3(0.0),0.08*strengthL);
            color+=float3(0.75,0.82,0.9)*streak*0.35*strengthL;
          } else if(settings.x<6.5) {
            float2 q=v.uv*float2(55.0*aspect,55.0)+float2(lt*0.06,sin(lt*0.2)*0.4+lt*0.03);
            float2 cell=floor(q); float2 f=fract(q)-0.5;
            float h=hash(cell);
            float tw=0.5+0.5*sin(lt*1.5+h*40.0);
            float mote=smoothstep(0.07,0.0,length(f))*step(0.93,h)*tw;
            color+=float3(1.0,0.93,0.8)*mote*0.45*strengthL;
          } else if(settings.x<7.5) {
            float2 q=v.uv*float2(7.0*aspect,7.0);
            float2 cell=floor(q); float2 f=fract(q);
            float h=hash(cell);
            float2 pos=0.5+0.32*float2(sin(lt*0.6+h*20.0),cos(lt*0.45+h*13.0));
            float d=length((f-pos)*float2(1.0,1.0));
            float pulse=0.5+0.5*sin(lt*2.0+h*30.0);
            float fly=exp(-d*d*260.0)*step(0.6,h)*pulse;
            color+=float3(0.85,1.0,0.45)*fly*1.1*strengthL;
          } else if(settings.x<8.5) {
            float2 o=v.uv-float2(-0.1,-0.2);
            float ang=atan2(o.y,o.x);
            float r=noise(float2(ang*18.0,lt*0.08))*noise(float2(ang*7.0+3.0,lt*0.05));
            float fall=clamp(1.0-length(o)*0.75,0.0,1.0);
            color+=float3(1.0,0.9,0.7)*pow(r,2.0)*fall*0.35*strengthL;
          } else if(settings.x<11.5) {
            // Ripple, shimmer and sway already moved the picture above.
          } else if(settings.x<12.5) {
            float cycle=floor(lt*0.35);
            float h=hash(float2(cycle,3.1));
            float f=fract(lt*0.35);
            float flash=step(0.8,h)*(exp(-f*30.0)+0.6*exp(-abs(f-0.08)*40.0));
            color+=float3(0.75,0.82,1.0)*flash*0.45*strengthL*(1.0-0.5*v.uv.y);
          } else if(settings.x<13.5) {
            color*=1.0+0.07*sin(lt*0.7)*strengthL;
            float l=dot(color,float3(0.299,0.587,0.114));
            color=mix(float3(l),color,1.0+0.12*sin(lt*0.45)*strengthL);
          } else if(settings.x<14.5) {
            float3 b=float3(0.0);
            for(int i=0;i<8;i++) {
              float a=float(i)*0.785398;
              b+=look(u,image.sample(s,uv+float2(cos(a),sin(a))*0.006*float2(1.0/max(aspect,0.1),1.0)).rgb);
            }
            b/=8.0;
            color+=max(b-0.55,0.0)*0.9*strengthL;
          } else if(settings.x<15.5) {
            float2 d=(v.uv-0.5)*float2(aspect/1.6,1.0);
            float vg=smoothstep(0.85,0.25,length(d)*1.25);
            color*=mix(1.0,vg,0.55*strengthL);
          } else {
            // Sound visualiser: bars along the bottom; heights from eight bands (u[11], u[12]).
            float bands[8]={u[11].x,u[11].y,u[11].z,u[11].w,u[12].x,u[12].y,u[12].z,u[12].w};
            float count=56.0;
            float x=clamp(v.uv.x,0.0,0.9999);
            float bar=floor(x*count);
            float pos=bar/(count-1.0)*7.0;
            int b0=min(int(floor(pos)),7);
            int b1=min(b0+1,7);
            float level=mix(bands[b0],bands[b1],fract(pos));
            level=max(level,0.03+0.02*sin(lt*1.3+bar*0.7));
            float height=level*(0.12+0.22*settings.y);
            float within=fract(x*count);
            float column=step(0.2,within)*step(within,0.8);
            float up=1.0-v.uv.y;
            float filled=column*step(up,height);
            float glow=column*exp(-max(up-height,0.0)*45.0)*0.3;
            float3 tint=mix(float3(0.56,0.46,1.0),float3(1.0,0.62,0.48),clamp(up/max(height,0.001),0.0,1.0));
            float shown=masks.sample(s,puv,uint(layer)).r;
            blendOver(color,alpha,tint,filled*0.85*shown);
            color+=tint*glow*shown;
          }
        }
        // The crest of a ring catches the light; over a video that light is all there is to see.
        color+=float3(0.82,0.92,1.0)*max(rings,0.0)*(overlay ? 0.3 : 0.12);
        // Pointer light: u[10] = pointer (unit, top-left origin), enabled.
        if(u[10].z>0.5) {
            float2 d=(v.uv-u[10].xy)*float2(aspect,1.0);
            float l=exp(-dot(d,d)*14.0);
            if(overlay) color+=float3(1.0,0.93,0.82)*l*0.14;
            else color=color*(1.0+0.22*l)+float3(1.0,0.93,0.82)*l*0.08;
        }
        // Clock: u[8] = rect (unit, top-left origin), u[9] = enabled, clock depth, behind subject, focus.
        float4 rect=u[8];
        if(u[9].x>0.5 && rect.z>0.0 && rect.w>0.0) {
            float cdepth=u[9].y;
            float2 cscreen=v.uv+off*(cdepth-focus);
            float2 cuv=(cscreen-rect.xy)/rect.zw;
            if(all(cuv>=0.0) && all(cuv<=1.0)) {
                float4 c=clock.sample(s,cuv);
                float hide=(u[9].z>0.5 && dset.w>0.5) ? smoothstep(cdepth-0.04,cdepth+0.06,near) : 0.0;
                c*= (1.0-hide);
                color=color*(1.0-c.a)+c.rgb;
                alpha=alpha*(1.0-c.a)+c.a;
            }
        }
        color=clamp(color,0.0,1.0);
        // macOS drops light without opacity over a video, so light brings as much opacity as it is bright.
        return float4(color, overlay ? clamp(max(alpha,max(color.r,max(color.g,color.b))),0.0,1.0) : 1.0);
    }

    struct TrailOut { float4 position [[position]]; float across; float along; };
    vertex TrailOut trailVertex(uint id [[vertex_id]], const device float4 *points [[buffer(0)]]) {
        float4 p=points[id];
        TrailOut o; o.position=float4(p.xy,0,1); o.across=p.z; o.along=clamp(p.w,0.0,1.0); return o;
    }
    float3 palette(constant float4 *colors, float x) {
        x=clamp(x,0.0,1.0)*3.0;
        int i=min(int(x),2);
        return mix(colors[i].rgb,colors[i+1].rgb,x-float(i));
    }
    fragment float4 trailFragment(TrailOut in [[stage_in]], constant float4 *colors [[buffer(0)]]) {
        float a=in.across;
        float glow=exp(-a*a*2.5);
        float core=exp(-a*a*28.0);
        float fade=pow(1.0-in.along,1.6);
        float3 c=palette(colors,in.along)*(glow*0.55+core*1.1)*fade;
        return float4(c,max(c.r,max(c.g,c.b)));
    }

    struct SparkOut { float4 position [[position]]; float size [[point_size]]; float alpha; float hue; };
    vertex SparkOut sparkVertex(uint id [[vertex_id]], const device float4 *points [[buffer(0)]]) {
        float4 p=points[id*2]; float4 extra=points[id*2+1];
        SparkOut o; o.position=float4(p.xy,0,1); o.size=p.z; o.alpha=p.w; o.hue=extra.x; return o;
    }
    fragment float4 sparkFragment(SparkOut in [[stage_in]], float2 pc [[point_coord]], constant float4 *colors [[buffer(0)]]) {
        float r=length(pc-0.5)*2.0;
        float g=exp(-r*r*5.0)*in.alpha;
        float3 c=palette(colors,in.hue)*g*1.2;
        return float4(c,max(c.r,max(c.g,c.b)));
    }
    """
}

/// The water rings of the last few clicks on the desktop.
struct ClickRipples {
    static let limit = 4
    static let duration: Double = 2.2
    static let none = [SIMD4<Float>](repeating: .zero, count: limit)
    private var items: [(position: SIMD2<Float>, start: Double)] = []

    var isEmpty: Bool { items.isEmpty }

    /// The oldest ring gives way when a fifth click comes.
    mutating func add(_ position: SIMD2<Float>, at time: Double) {
        guard position.x.isFinite, position.y.isFinite else { return }
        items.append((position, time))
        if items.count > Self.limit { items.removeFirst(items.count - Self.limit) }
    }

    mutating func clear() { items.removeAll() }

    /// Drops finished rings; true while any are drawn, and once more when the last one ends.
    mutating func advance(now: Double) -> Bool {
        guard !items.isEmpty else { return false }
        items.removeAll { now - $0.start > Self.duration }
        return true
    }

    func uniforms(now: Double) -> [SIMD4<Float>] {
        var values = items.map { SIMD4<Float>($0.position.x, $0.position.y, Float(max(0, now - $0.start)), 1) }
        while values.count < Self.limit { values.append(.zero) }
        return values
    }
}

/// Animation speed is based on elapsed seconds, never the number of rendered frames.
enum SceneFrameTiming {
    static func animationStep(elapsed: TimeInterval, speed: Float) -> Float {
        guard elapsed.isFinite, speed.isFinite else { return 0 }
        // Avoid a large visual jump after stalls; pausing separately resets the clock.
        return Float(min(max(elapsed, 0), 0.1)) * max(speed, 0)
    }
}

enum ScenePreviewClipError: LocalizedError {
    case unavailable, failed

    var errorDescription: String? {
        switch self {
        case .unavailable: String(localized: "This Mac can't record a preview clip.")
        case .failed: String(localized: "The preview clip could not be recorded.")
        }
    }
}

/// A Scene's preview clip: a few seconds of the picture with its effects (or the start of the
/// video), so reviewers and people browsing see the Scene move without opening it.
enum ScenePreviewClip {
    static let seconds = 6.0
    static let framesPerSecond = 30
    static let maximumSide = 1280
    static let maximumBytes: Int64 = 40 * 1024 * 1024

    /// The clip's size: the picture's shape, the long side at most `maximumSide`, even numbers.
    static func clipSize(for picture: CGSize, maximumSide: Int = maximumSide) -> CGSize {
        guard picture.width > 0, picture.height > 0, picture.width.isFinite, picture.height.isFinite else {
            return CGSize(width: 1280, height: 720)
        }
        let width = Double(picture.width), height = Double(picture.height)
        let long = max(width, height), target = min(long, Double(maximumSide))
        func even(_ value: Double) -> Double { max(2, (value / 2).rounded(.down) * 2) }
        // The long side is exactly `target`; only the short side is scaled.
        return width >= height
            ? CGSize(width: even(target), height: even(height * target / long))
            : CGSize(width: even(width * target / long), height: even(target))
    }

    /// Renders a still Scene frame by frame (no window) and encodes it as H.264 MP4.
    /// Runs for a few seconds; call it off the main thread.
    static func recordStill(picture: URL, layers: [SceneLayer], effect: SceneEffect, to output: URL) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw ScenePreviewClipError.unavailable }
        let renderer = try SceneRenderer(device: device, url: picture, effect: effect, mode: .fill, maxPixel: maximumSide)
        renderer.layers = layers
        let size = clipSize(for: renderer.pictureSize)
        let width = Int(size.width), height = Int(size.height)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let target = device.makeTexture(descriptor: descriptor) else { throw ScenePreviewClipError.unavailable }

        try? FileManager.default.removeItem(at: output)
        let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 4_000_000]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ])
        guard writer.canAdd(input) else { throw ScenePreviewClipError.failed }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? ScenePreviewClipError.failed }
        writer.startSession(atSourceTime: .zero)

        let frames = Int(seconds * Double(framesPerSecond))
        for frame in 0..<frames {
            guard renderer.renderOffscreen(into: target, time: Float(frame) / Float(framesPerSecond)) else {
                writer.cancelWriting()
                throw ScenePreviewClipError.failed
            }
            var waited = 0
            while !input.isReadyForMoreMediaData {
                Thread.sleep(forTimeInterval: 0.005)
                waited += 1
                if waited > 2000 { writer.cancelWriting(); throw ScenePreviewClipError.failed }
            }
            guard let pool = adaptor.pixelBufferPool else { writer.cancelWriting(); throw ScenePreviewClipError.failed }
            var pixelBuffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer)
            guard let buffer = pixelBuffer else { writer.cancelWriting(); throw ScenePreviewClipError.failed }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                target.getBytes(base, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(framesPerSecond))) else {
                writer.cancelWriting()
                throw writer.error ?? ScenePreviewClipError.failed
            }
        }
        input.markAsFinished()
        let finished = DispatchSemaphore(value: 0)
        writer.finishWriting { finished.signal() }
        finished.wait()
        guard writer.status == .completed else { throw writer.error ?? ScenePreviewClipError.failed }
    }

    /// The first seconds of a video Scene, scaled down, as MP4.
    static func recordVideo(from video: URL, to output: URL) async throws {
        try? FileManager.default.removeItem(at: output)
        let asset = UntrustedMedia.video(video)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPreset1280x720) else {
            throw ScenePreviewClipError.unavailable
        }
        let duration = try await asset.load(.duration)
        let length = CMTimeMinimum(duration, CMTime(seconds: seconds, preferredTimescale: 600))
        session.outputURL = output
        session.outputFileType = .mp4
        session.timeRange = CMTimeRange(start: .zero, duration: length)
        session.shouldOptimizeForNetworkUse = true
        await session.export()
        guard session.status == .completed else { throw session.error ?? ScenePreviewClipError.failed }
    }
}
