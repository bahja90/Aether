import AppKit
import MetalKit

/// First scene-renderer prototype: image compositing with procedural atmosphere.
/// Time advances only while playing; no catch-up jump after a pause.
final class MetalSceneView: MTKView {
    private var sceneRenderer: SceneRenderer?
    var crop: CropPosition = .center { didSet { sceneRenderer?.crop = crop } }
    var speed: Float = 1 {
        didSet { sceneRenderer?.speed = speed }
    }

    init(url: URL, effect: SceneEffect, mode: WallpaperScalingMode) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw SceneFailure.unavailable }
        super.init(frame: .zero, device: device)
        colorPixelFormat = .bgra8Unorm
        framebufferOnly = true
        preferredFramesPerSecond = 30
        enableSetNeedsDisplay = false
        let renderer = try SceneRenderer(device: device, url: url, effect: effect, mode: mode)
        sceneRenderer = renderer
        delegate = renderer
    }

    required init(coder: NSCoder) {
        super.init(frame: .zero, device: MTLCreateSystemDefaultDevice())
    }

    func setPlaying(_ playing: Bool) {
        if isPaused == playing { sceneRenderer?.lastFrame = nil }
        isPaused = !playing
        if !playing { draw() }
    }
}

private enum SceneFailure: Error { case unavailable }

private final class SceneRenderer: NSObject, MTKViewDelegate {
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let texture: MTLTexture
    private let effect: SceneEffect
    private let mode: WallpaperScalingMode
    private var time: Float = 0
    var lastFrame: TimeInterval?
    var speed: Float = 1
    var crop: CropPosition = .center

    init(device: MTLDevice, url: URL, effect: SceneEffect, mode: WallpaperScalingMode) throws {
        guard let queue = device.makeCommandQueue() else { throw SceneFailure.unavailable }
        self.queue = queue
        self.effect = effect
        self.mode = mode
        let library = try device.makeLibrary(source: Self.shader, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "sceneVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "sceneFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        texture = try MTKTextureLoader(device: device).newTexture(URL: url, options: [
            .SRGB: false, .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue)
        ])
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let command = queue.makeCommandBuffer(),
              let encoder = command.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let lastFrame { time += Float(min(now - lastFrame, 0.1)) * speed }
        lastFrame = now
        // Two aligned float4 values, matching the shader's constant buffer.
        var uniforms: [SIMD4<Float>] = [
            SIMD4(time, Float(view.drawableSize.width), Float(view.drawableSize.height), effect.shaderIndex),
            SIMD4(Float(texture.width), Float(texture.height), mode == .fill ? 1 : 0, 0),
            SIMD4(Float(crop.horizontal), Float(crop.vertical), 0, 0)
        ]
        encoder.setRenderPipelineState(pipeline)
        uniforms.withUnsafeMutableBytes { bytes in
            if let address = bytes.baseAddress {
                encoder.setFragmentBytes(address, length: bytes.count, index: 0)
            }
        }
        encoder.setFragmentTexture(texture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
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
    fragment float4 sceneFragment(Vertex v [[stage_in]],
        constant float4 *u [[buffer(0)]], texture2d<float> image [[texture(0)]]) {
        constexpr sampler s(filter::linear, address::clamp_to_edge);
        float t=u[0].x, aspect=u[0].y/max(u[0].z,1.0);
        float source=u[1].x/max(u[1].y,1.0);
        float2 scale=float2(1);
        bool fill=u[1].z>0.5;
        if ((aspect>source)==fill) scale.y=source/aspect;
        else scale.x=aspect/source;
        float2 uv=fill ? v.uv*scale+(1.0-scale)*u[2].xy : (v.uv-0.5)*scale+0.5;
        if(any(uv<0.0)||any(uv>1.0)) return float4(0,0,0,1);
        float3 color=image.sample(s,uv).rgb;
        if(u[0].w>0.5 && u[0].w<1.5) {
            float n=noise(v.uv*float2(5,3)+float2(t*0.025,0));
            n+=0.5*noise(v.uv*float2(11,7)-float2(t*0.017,0));
            float fog=clamp((n-0.45)*0.20,0.0,0.16)*(0.3+0.7*v.uv.y);
            color=mix(color,float3(0.65,0.72,0.76),fog);
        } else if(u[0].w>1.5) {
            float2 p=v.uv*float2(40*aspect,40)+float2(t*0.15,t*0.7);
            float2 cell=floor(p); float2 f=fract(p)-0.5;
            float spark=smoothstep(0.12,0.0,length(f))*step(0.975,hash(cell));
            color+=float3(1.0,0.28,0.04)*spark*0.65;
        }
        return float4(color,1);
    }
    """
}
