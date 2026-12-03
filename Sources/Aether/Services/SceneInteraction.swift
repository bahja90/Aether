import Foundation
import simd

/// Pointer-driven motion for Living Scenes. Pure value types so they can be unit tested on any platform.

/// Eases the depth tilt toward the pointer so the picture glides instead of snapping.
struct TiltFollower: Equatable {
    var current = SIMD2<Float>(0, 0)
    var target = SIMD2<Float>(0, 0)
    /// Higher is snappier; about 5 feels like a camera on a soft spring.
    var responsiveness: Float = 5

    /// Returns true while the tilt is still visibly moving.
    @discardableResult
    mutating func step(dt: Float) -> Bool {
        guard dt.isFinite, dt > 0 else { return isMoving }
        let blend = 1 - exp(-min(dt, 0.1) * responsiveness)
        current += (target - current) * blend
        if !isMoving { current = target }
        return isMoving
    }

    var isMoving: Bool { simd_length(target - current) > 0.0004 }

    /// Pointer position relative to the view's centre, clamped to -1...1 (y points up).
    static func normalized(x: Float, y: Float, width: Float, height: Float) -> SIMD2<Float> {
        guard width > 0, height > 0, x.isFinite, y.isFinite else { return .zero }
        return simd_clamp(SIMD2((x / width) * 2 - 1, (y / height) * 2 - 1), SIMD2(repeating: -1), SIMD2(repeating: 1))
    }
}

/// The glowing ribbon that follows the cursor. Points are in drawable pixels, y down.
struct CursorTrail {
    struct Point: Equatable { var position: SIMD2<Float>; var time: Double }

    private(set) var points: [Point] = []
    var lifetime: Double = 0.5
    var maximumPoints = 48
    /// Ignore jitter smaller than this many pixels.
    var minimumSpacing: Float = 2

    var isAlive: Bool { !points.isEmpty }

    mutating func add(_ position: SIMD2<Float>, at time: Double) {
        guard position.x.isFinite, position.y.isFinite else { return }
        if let last = points.last, simd_distance(last.position, position) < minimumSpacing {
            points[points.count - 1].time = time
            return
        }
        // Fill large jumps so a fast flick still draws a smooth curve.
        if let last = points.last {
            let distance = simd_distance(last.position, position)
            let steps = min(Int(distance / 24), 6)
            if steps > 0 {
                for index in 1...steps {
                    let t = Float(index) / Float(steps + 1)
                    points.append(Point(position: simd_mix(last.position, position, SIMD2(repeating: t)),
                                        time: last.time + (time - last.time) * Double(t)))
                }
            }
        }
        points.append(Point(position: position, time: time))
        if points.count > maximumPoints { points.removeFirst(points.count - maximumPoints) }
    }

    mutating func prune(now: Double) {
        points.removeAll { now - $0.time > lifetime }
    }

    mutating func clear() { points.removeAll() }

    /// Triangle-strip vertices: (x, y in NDC, across -1/+1, along 0 = head … 1 = tail).
    func stripVertices(now: Double, drawable: SIMD2<Float>, width: Float) -> [SIMD4<Float>] {
        guard points.count >= 2, drawable.x > 0, drawable.y > 0 else { return [] }
        var vertices: [SIMD4<Float>] = []
        vertices.reserveCapacity(points.count * 2)
        let count = points.count
        for index in 0..<count {
            let point = points[index]
            let previous = points[max(index - 1, 0)].position
            let next = points[min(index + 1, count - 1)].position
            var direction = next - previous
            if simd_length(direction) < 0.001 { direction = SIMD2(1, 0) }
            direction = simd_normalize(direction)
            let normal = SIMD2(-direction.y, direction.x)
            // Head is the newest point (end of the array).
            let along = Float(count - 1 - index) / Float(max(count - 1, 1))
            let age = Float(max(0, min(1, (now - point.time) / lifetime)))
            let halfWidth = width * (1 - along * 0.75) * (1 - age * 0.5)
            for side in [Float(-1), Float(1)] {
                let p = point.position + normal * halfWidth * side
                vertices.append(SIMD4(p.x / drawable.x * 2 - 1, 1 - p.y / drawable.y * 2, side, max(along, age)))
            }
        }
        return vertices
    }
}

/// Small glowing sparks shed by the trail. Deterministic random numbers keep tests stable.
struct SparkField {
    struct Spark: Equatable {
        var position: SIMD2<Float>
        var velocity: SIMD2<Float>
        var age: Float
        var life: Float
        var size: Float
        var hue: Float
    }

    private(set) var sparks: [Spark] = []
    var maximum = 160
    private var seed: UInt64

    init(seed: UInt64 = 0x9E37_79B9_7F4A_7C15) { self.seed = seed }

    var isAlive: Bool { !sparks.isEmpty }

    private mutating func random() -> Float {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Float(seed >> 40) / Float(1 << 24)
    }

    /// Emits sparks around `position`, more when the cursor moves fast. `scale` is the backing scale.
    mutating func emit(at position: SIMD2<Float>, pointerVelocity: SIMD2<Float>, scale: Float, dt: Float) {
        let speed = simd_length(pointerVelocity)
        guard speed.isFinite, dt.isFinite, dt > 0 else { return }
        let rate = min(speed / max(scale, 1) * 0.12, 220) // sparks per second
        var count = Int(rate * dt)
        if random() < rate * dt - Float(count) { count += 1 }
        for _ in 0..<count where sparks.count < maximum {
            let angle = random() * 2 * .pi
            let burst = (12 + random() * 40) * scale
            let drift = -pointerVelocity * 0.06
            sparks.append(Spark(position: position + SIMD2(random() - 0.5, random() - 0.5) * 6 * scale,
                                velocity: SIMD2(cos(angle), sin(angle)) * burst + drift,
                                age: 0, life: 0.35 + random() * 0.55,
                                size: (2.5 + random() * 4) * scale, hue: random()))
        }
    }

    mutating func update(dt: Float) {
        guard dt.isFinite, dt > 0 else { return }
        let step = min(dt, 0.1)
        for index in sparks.indices {
            sparks[index].age += step
            sparks[index].velocity *= exp(-2.2 * step)
            // Light upward float, like embers.
            sparks[index].velocity.y -= 18 * step
            sparks[index].position += sparks[index].velocity * step
        }
        sparks.removeAll { $0.age >= $0.life }
    }

    mutating func clear() { sparks.removeAll() }

    /// Point vertices: (x, y NDC, size px, alpha) and the colour position along the palette.
    func vertices(drawable: SIMD2<Float>) -> [SIMD4<Float>] {
        guard drawable.x > 0, drawable.y > 0 else { return [] }
        var result: [SIMD4<Float>] = []
        result.reserveCapacity(sparks.count * 2)
        for spark in sparks {
            let fade = 1 - spark.age / spark.life
            result.append(SIMD4(spark.position.x / drawable.x * 2 - 1, 1 - spark.position.y / drawable.y * 2,
                                spark.size * (0.6 + 0.4 * fade), fade * fade))
            result.append(SIMD4(spark.hue, 0, 0, 0))
        }
        return result
    }
}
