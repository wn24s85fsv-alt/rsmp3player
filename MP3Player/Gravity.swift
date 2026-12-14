import SwiftUI
import CoreMotion
import UIKit

/// Gravity mode: the playlist covers fall, bounce and roll as you tilt the phone.
@MainActor
final class GravityWorld: NSObject, ObservableObject {
    struct Body: Identifiable {
        let id: URL
        var p: CGPoint
        var v: CGVector
        var angle: Double
        var spin: Double
        var size: CGFloat
        var held = false
    }

    @Published private(set) var bodies: [Body] = []
    private var size: CGSize = .zero
    private let motion = CMMotionManager()
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var lastBump = 0.0

    func start(playlists: [Playlist], size: CGSize) {
        self.size = size
        sync(playlists: playlists, size: size)
        if motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive {
            motion.deviceMotionUpdateInterval = 1.0 / 60
            motion.startDeviceMotionUpdates()
        }
        if link == nil {
            let link = CADisplayLink(target: self, selector: #selector(step(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
            last = 0
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
        motion.stopDeviceMotionUpdates()
    }

    private func tileSize(count: Int, in size: CGSize) -> CGFloat {
        let n = CGFloat(max(1, count))
        return min(150, max(64, (size.width * size.height * 0.33 / n).squareRoot()))
    }

    func sync(playlists: [Playlist], size: CGSize) {
        self.size = size
        let s = tileSize(count: playlists.count, in: size)
        var next: [Body] = []
        for (i, pl) in playlists.enumerated() {
            if var existing = bodies.first(where: { $0.id == pl.id }) {
                existing.size = s
                next.append(existing)
            } else {
                next.append(Body(id: pl.id,
                                 p: CGPoint(x: CGFloat.random(in: s / 2...max(s / 2 + 1, size.width - s / 2)),
                                            y: s / 2 + CGFloat(i % 4) * s * 0.3),
                                 v: CGVector(dx: CGFloat.random(in: -80...80), dy: 0),
                                 angle: Double.random(in: -25...25), spin: Double.random(in: -2...2), size: s))
            }
        }
        bodies = next
    }

    // MARK: Touch

    func drag(_ id: URL, to point: CGPoint) {
        guard let i = bodies.firstIndex(where: { $0.id == id }) else { return }
        bodies[i].held = true
        bodies[i].v = .zero
        bodies[i].p = point
    }

    func release(_ id: URL, velocity: CGSize) {
        guard let i = bodies.firstIndex(where: { $0.id == id }) else { return }
        bodies[i].held = false
        bodies[i].v = CGVector(dx: min(2500, max(-2500, velocity.width)), dy: min(2500, max(-2500, velocity.height)))
        bodies[i].spin = Double(velocity.width) / 60
    }

    // MARK: Physics

    @objc private func step(_ link: CADisplayLink) {
        if last == 0 { last = link.timestamp; return }
        let dt = min(1.0 / 30, link.timestamp - last)
        last = link.timestamp

        var g = CGVector(dx: 0, dy: 2600)
        var jolt = CGVector.zero
        if let m = motion.deviceMotion {
            g = CGVector(dx: m.gravity.x * 2600, dy: -m.gravity.y * 2600)
            let ua = m.userAcceleration
            if abs(ua.x) + abs(ua.y) > 0.6, link.timestamp - lastBump > 0.15 {
                lastBump = link.timestamp
                jolt = CGVector(dx: -ua.x * 900, dy: ua.y * 900)
            }
        }

        let sub = 2
        let h = dt / Double(sub)
        for _ in 0..<sub {
            for i in bodies.indices where !bodies[i].held {
                bodies[i].v.dx += (g.dx * h) + jolt.dx / CGFloat(sub)
                bodies[i].v.dy += (g.dy * h) + jolt.dy / CGFloat(sub)
                bodies[i].v.dx *= 0.998
                bodies[i].v.dy *= 0.998
                bodies[i].p.x += bodies[i].v.dx * h
                bodies[i].p.y += bodies[i].v.dy * h
                walls(i)
            }
            collide()
        }
        for i in bodies.indices {
            bodies[i].angle += bodies[i].spin * dt * 57.3
            bodies[i].spin *= 0.985
        }
    }

    private func walls(_ i: Int) {
        let r = bodies[i].size / 2
        let bounce: CGFloat = 0.42
        if bodies[i].p.y > size.height - r {
            bodies[i].p.y = size.height - r
            if bodies[i].v.dy > 0 { bodies[i].v.dy *= -bounce }
            bodies[i].v.dx *= 0.985
            bodies[i].spin = Double(bodies[i].v.dx / r)       // roll along the floor
        }
        if bodies[i].p.y < r {
            bodies[i].p.y = r
            if bodies[i].v.dy < 0 { bodies[i].v.dy *= -bounce }
        }
        if bodies[i].p.x < r {
            bodies[i].p.x = r
            if bodies[i].v.dx < 0 { bodies[i].v.dx *= -bounce }
            bodies[i].spin = -Double(bodies[i].v.dy / r)
        }
        if bodies[i].p.x > size.width - r {
            bodies[i].p.x = size.width - r
            if bodies[i].v.dx > 0 { bodies[i].v.dx *= -bounce }
            bodies[i].spin = Double(bodies[i].v.dy / r)
        }
    }

    private func collide() {
        let n = bodies.count
        guard n > 1 else { return }
        for a in 0..<(n - 1) {
            for b in (a + 1)..<n {
                let dx = bodies[b].p.x - bodies[a].p.x
                let dy = bodies[b].p.y - bodies[a].p.y
                let minDist = (bodies[a].size + bodies[b].size) * 0.46
                let d2 = dx * dx + dy * dy
                guard d2 < minDist * minDist, d2 > 0.0001 else { continue }
                let d = d2.squareRoot()
                let nx = dx / d, ny = dy / d
                let overlap = minDist - d
                let aHeld = bodies[a].held, bHeld = bodies[b].held
                let wa: CGFloat = aHeld ? 0 : (bHeld ? 1 : 0.5)
                let wb: CGFloat = bHeld ? 0 : (aHeld ? 1 : 0.5)
                bodies[a].p.x -= nx * overlap * wa
                bodies[a].p.y -= ny * overlap * wa
                bodies[b].p.x += nx * overlap * wb
                bodies[b].p.y += ny * overlap * wb
                let rvx = bodies[b].v.dx - bodies[a].v.dx
                let rvy = bodies[b].v.dy - bodies[a].v.dy
                let along = rvx * nx + rvy * ny
                if along < 0 {
                    let j = -(1 + 0.35) * along / 2
                    if !aHeld {
                        bodies[a].v.dx -= j * nx
                        bodies[a].v.dy -= j * ny
                        bodies[a].spin += Double(-rvy * nx + rvx * ny) / 400
                    }
                    if !bHeld {
                        bodies[b].v.dx += j * nx
                        bodies[b].v.dy += j * ny
                        bodies[b].spin -= Double(-rvy * nx + rvx * ny) / 400
                    }
                }
            }
        }
    }
}

struct GravityHome: View {
    @EnvironmentObject private var player: Player
    @StateObject private var world = GravityWorld()
    let onOpen: (Playlist) -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(world.bodies) { b in
                    if let playlist = player.playlists.first(where: { $0.id == b.id }) {
                        CoverTile(playlist: playlist)
                            .frame(width: b.size, height: b.size)
                            .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                            .rotationEffect(.degrees(b.angle))
                            .position(b.p)
                            .onTapGesture { onOpen(playlist) }
                            .gesture(
                                DragGesture(minimumDistance: 4, coordinateSpace: .named("gravity"))
                                    .onChanged { g in world.drag(b.id, to: g.location) }
                                    .onEnded { g in
                                        world.release(b.id, velocity: g.velocity)
                                    }
                            )
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .coordinateSpace(name: "gravity")
            .onAppear { world.start(playlists: player.playlists, size: geo.size) }
            .onDisappear { world.stop() }
            .onChange(of: player.playlists) { _, lists in world.sync(playlists: lists, size: geo.size) }
            .onChange(of: geo.size) { _, size in world.sync(playlists: player.playlists, size: size) }
        }
    }
}
