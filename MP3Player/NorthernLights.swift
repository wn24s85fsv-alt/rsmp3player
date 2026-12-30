import SwiftUI
import MetalKit
import Combine

/// Northern Lights theme: a night sky whose lights move with the music, and a shooting star for every new song.
struct NorthernLightsBackground: View {
    @State private var star: ShootingStar.Flight?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                LinearGradient(stops: [.init(color: Color(hex: "02040D")!, location: 0),
                                       .init(color: Color(hex: "06142A")!, location: 0.55),
                                       .init(color: Color(hex: "0C2B3A")!, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                Stars()
                LightsView(scene: .aurora)
                if let star { ShootingStar(flight: star).id(star.id) }
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    ZStack {
                        Hills(points: Hills.far).fill(Color(hex: "07131D")!)
                        Hills(points: Hills.near).fill(Color(hex: "03090F")!)
                    }
                    .frame(height: geo.size.height * 0.2)
                }
            }
            .onReceive(Player.newSongs) { _ in
                guard !UIAccessibility.isReduceMotionEnabled else { return }
                star = ShootingStar.Flight(in: geo.size)
            }
        }
    }
}

/// Neon Rain theme: a rainy city whose windows and neon tubes light up with the music.
/// Big drops and new songs bring soft lightning.
struct NeonRainBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "05050F")!, Color(hex: "3A0D3A")!], startPoint: .top, endPoint: .bottom)
            LightsView(scene: .city)
        }
        .onReceive(Player.newSongs) { _ in MusicPulse.shared.strike() }
    }
}

private extension Player {
    /// Only the song changes. Observing the whole player would redraw the sky 4 times a second.
    static var newSongs: AnyPublisher<Track?, Never> {
        guard let player = Player.shared else { return Empty().eraseToAnyPublisher() }
        return player.$current.removeDuplicates().dropFirst().filter { $0 != nil }
            .receive(on: DispatchQueue.main).eraseToAnyPublisher()
    }
}

private struct Stars: View {
    var body: some View {
        Canvas { context, size in
            // the same sky every time it is drawn
            var seed: UInt64 = 42
            func random() -> Double {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Double(seed >> 33) / Double(1 << 31)
            }
            for _ in 0..<Int(size.width * size.height / 3600) {
                let r = pow(random(), 3) * 1.1 + 0.35
                let color = random() < 0.3 ? Color(red: 0.75, green: 0.84, blue: 1) : .white
                let alpha = 0.25 + random() * 0.65
                let x = random() * size.width, y = pow(random(), 1.3) * size.height
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                             with: .color(color.opacity(alpha)))
            }
        }
    }
}

private struct Hills: Shape {
    let points: [(Double, Double)]
    static let far: [(Double, Double)] = [(0, 120), (90, 84), (160, 110), (280, 44), (375, 102), (455, 78), (585, 140),
                                          (710, 62), (800, 102), (910, 36), (1015, 110), (1100, 80), (1200, 124)]
    static let near: [(Double, Double)] = [(0, 160), (130, 126), (240, 152), (390, 106), (530, 156), (650, 134),
                                           (810, 168), (940, 116), (1060, 156), (1200, 134)]

    func path(in rect: CGRect) -> Path {
        // a phone shows the middle part, so the hills don't get squeezed into spikes
        let shown = min(1200, max(520, rect.width * 1.1)), left = (1200 - shown) / 2
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        let place = { (p: (Double, Double)) in
            CGPoint(x: rect.minX + (p.0 - left) / shown * rect.width, y: rect.minY + p.1 / 200 * rect.height)
        }
        path.addLine(to: CGPoint(x: place(points[0]).x, y: rect.maxY))
        points.forEach { path.addLine(to: place($0)) }
        path.addLine(to: CGPoint(x: place(points[points.count - 1]).x, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct ShootingStar: View {
    struct Flight {
        let id = UUID()
        let from: CGPoint
        let far: CGFloat

        init(in size: CGSize) {
            from = CGPoint(x: size.width * .random(in: 0.45...0.95), y: size.height * .random(in: 0.08...0.25))
            far = .random(in: 220...360)
        }
    }

    let flight: Flight
    @State private var gone = false
    @State private var glow = 0.0

    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [.white, .clear], startPoint: .leading, endPoint: .trailing))
            .frame(width: 120, height: 2)
            .scaleEffect(x: gone ? 1 : 0.2, anchor: .leading)
            .rotationEffect(.degrees(-28), anchor: .leading)
            .offset(x: flight.from.x - (gone ? flight.far : 0), y: flight.from.y + (gone ? flight.far * 0.53 : 0))
            .opacity(glow)
            .onAppear {
                withAnimation(.easeOut(duration: 0.9)) { gone = true }
                withAnimation(.easeOut(duration: 0.25)) { glow = 1 }
                withAnimation(.easeIn(duration: 0.6).delay(0.3)) { glow = 0 }
            }
    }
}

// MARK: - The lights (Metal)

private enum LightsScene { case aurora, city }

private struct LightsView: UIViewRepresentable {
    let scene: LightsScene
    func makeUIView(context: Context) -> LightsMetalView { LightsMetalView(scene: scene) }
    func updateUIView(_ view: LightsMetalView, context: Context) {}
    static func dismantleUIView(_ view: LightsMetalView, coordinator: ()) { view.isPaused = true }
}

private final class LightsMetalView: MTKView, MTKViewDelegate {
    private struct Uniforms {
        var size: SIMD2<Float>
        var t: Float, bass: Float, mid: Float, treble: Float, flash: Float
    }

    private struct Kit {
        let device: MTLDevice
        let queue: MTLCommandQueue
        let pipeline: MTLRenderPipelineState
    }

    /// Built once per scene. The shader is compiled on the device, so the build needs no Metal toolchain.
    /// nil = no lights; the sky behind them stays.
    private static let auroraKit = makeKit(northernLightsShader)
    private static let cityKit = makeKit(neonRainShader)

    private static func makeKit(_ shader: String) -> Kit? {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        do {
            let library = try device.makeLibrary(source: shader, options: nil)
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: "sky_vertex")
            d.fragmentFunction = library.makeFunction(name: "sky_fragment")
            d.colorAttachments[0].pixelFormat = .bgra8Unorm
            return Kit(device: device, queue: queue, pipeline: try device.makeRenderPipelineState(descriptor: d))
        } catch {
            print("lights: \(error)")
            return nil
        }
    }

    private let scene: LightsScene
    private let kit: Kit?

    init(scene: LightsScene) {
        self.scene = scene
        kit = scene == .city ? Self.cityKit : Self.auroraKit
        super.init(frame: .zero, device: kit?.device)
        isOpaque = false
        backgroundColor = .clear
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        colorPixelFormat = .bgra8Unorm
        isUserInteractionEnabled = false
        autoResizeDrawable = false
        preferredFramesPerSecond = 60
        isPaused = true
        delegate = self
    }

    required init(coder: NSCoder) { fatalError() }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        isPaused = window == nil || kit == nil
    }

    /// The lights are soft, so they are drawn small and stretched. The city needs to be sharper.
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let soft = scene == .city ? min(2, 1700 / max(bounds.width, bounds.height))
                                  : min(1, 900 / max(bounds.width, bounds.height))
        drawableSize = CGSize(width: (bounds.width * soft).rounded(), height: (bounds.height * soft).rounded())
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard UIApplication.shared.applicationState != .background, drawableSize.width >= 1,
              let kit, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = kit.queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        preferredFramesPerSecond = ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60
        let pulse = MusicPulse.shared
        pulse.step()
        var u = Uniforms(size: SIMD2(Float(drawableSize.width), Float(drawableSize.height)),
                         t: pulse.clock, bass: pulse.bass, mid: pulse.mid, treble: pulse.treble, flash: pulse.flash)
        encoder.setRenderPipelineState(kit.pipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}

/// The same lights as in the Windows app (windows/ui/scenes.js).
private let northernLightsShader = """
#include <metal_stdlib>
using namespace metal;
struct U { float2 size; float t, bass, mid, treble; };
vertex float4 sky_vertex(uint i [[vertex_id]]) {
    float2 p[3] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };
    return float4(p[i], 0, 1);
}
static float rnd(float x) { return fract(sin(x * 127.1) * 43758.5453); }
static float wave(float x) { float i = floor(x), f = x - i; f = f * f * (3. - 2. * f); return mix(rnd(i), rnd(i + 1.), f); }
fragment float4 sky_fragment(float4 pos [[position]], constant U &u [[buffer(0)]]) {
    float2 p = float2(pos.x, u.size.y - pos.y) / u.size;
    float x = p.x * clamp(u.size.x / u.size.y, .8, 2.4), t = u.t;
    float3 sum = float3(0.);
    for (int i = 0; i < 3; i++) {
        float n = float(i), at = x + n * 7.3;
        float fold = wave(at * 1.6 + t * .11 + n) + .45 * wave(at * 4.1 - t * .17);
        float foot = .34 + n * .13 + (fold - .7) * .3;            // the lower edge of the curtain
        float up = p.y - foot, tall = .2 + .1 * wave(at * 2.3 - t * .2) + .16 * u.bass;
        float glow = smoothstep(-.035, .02, up) * exp(-max(up, 0.) / tall);
        float rays = .5 + .5 * wave(at * 26. + fold * 9. + t * .5) + (.25 + u.treble) * wave(at * 71. - t * .9) - .2;
        float patchy = smoothstep(.15, .8, wave(at * 1.1 - t * .07 + n * 3.));
        float h = clamp(up / (tall * 1.8), 0., 1.);
        float3 low = mix(float3(.12, 1., .55), float3(.1, .85, .85), n * .4);
        float3 high = 1.5 * mix(float3(.45, .25, 1.), float3(1., .25, .65), .5 * n * u.mid + .2 * n);
        sum += mix(low, high, smoothstep(.05, .85, h)) * glow * rays * patchy * (.62 - n * .12) * (.75 + .9 * u.bass);
    }
    sum *= 1. - smoothstep(.7, 1.05, p.y);
    sum = 1. - exp(-sum * 1.35);
    sum += (rnd(dot(pos.xy, float2(.7, 1.3)) + fract(t)) - .5) / 200.;   // no stripes in the dark parts
    sum = clamp(sum, 0., 1.);
    return float4(sum, max(sum.r, max(sum.g, sum.b)));   // see-through where it is dark, so the stars show
}
"""
