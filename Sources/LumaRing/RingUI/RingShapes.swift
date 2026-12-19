import CoreGraphics
import SwiftUI

enum RingAngleMath {
    /// Returns sector index [0..<count] clockwise starting from 12 o'clock (0°).
    /// Divider lies exactly at 12:00 and 6:00 for even sector counts.
    static func sectorIndex(point: CGPoint, center: CGPoint, count: Int, deadZoneRadius: CGFloat, maxRadius: CGFloat = .infinity) -> Int? {
        guard count > 0 else { return nil }
        let dx = point.x - center.x
        let dy = center.y - point.y // Y flipped so up is positive
        let dist = hypot(dx, dy)
        if dist < deadZoneRadius || dist > maxRadius {
            return nil
        }
        var deg = atan2(dx, dy) * 180.0 / .pi
        if deg < 0 { deg += 360.0 }
        let sliceSpan = 360.0 / Double(count)
        let idx = Int(deg / sliceSpan) % count
        return idx
    }

    /// Hysteresis-stabilized sector hit-testing to eliminate jitter around the center hub and slice borders.
    static func sectorIndexWithHysteresis(
        point: CGPoint,
        center: CGPoint,
        count: Int,
        currentIndex: Int?,
        innerDeadEnter: CGFloat = 36,
        innerDeadExit: CGFloat = 46,
        maxRadius: CGFloat = 320,
        edgeHysteresisDegrees: Double = 3.5
    ) -> Int? {
        guard count > 0 else { return nil }
        let dx = point.x - center.x
        let dy = center.y - point.y
        let dist = hypot(dx, dy)

        if dist > maxRadius {
            return nil
        }
        if currentIndex == nil {
            if dist < innerDeadExit { return nil }
        } else {
            if dist < innerDeadEnter { return nil }
        }

        var deg = atan2(dx, dy) * 180.0 / .pi
        if deg < 0 { deg += 360.0 }
        let span = 360.0 / Double(count)
        let rawIdx = Int(deg / span) % count

        if let cur = currentIndex, cur >= 0 && cur < count, rawIdx != cur {
            let curCenterDeg = (Double(cur) + 0.5) * span
            var diff = deg - curCenterDeg
            while diff > 180 { diff -= 360 }
            while diff < -180 { diff += 360 }
            if abs(diff) <= (span / 2.0 + edgeHysteresisDegrees) {
                return cur
            }
        }
        return rawIdx
    }

    /// Computes a continuous unwrapped target angle (radians) along the shortest arc from `current` to `target`.
    /// Prevents 315-degree spin-around jumps across the +/-pi boundary.
    static func shortestUnwrappedAngle(from current: Double, to target: Double) -> Double {
        let delta = atan2(sin(target - current), cos(target - current))
        return current + delta
    }

    /// SwiftUI angle (0° = 3 o'clock, -90° = 12 o'clock) for sector start.
    static func startAngleDegrees(index: Int, count: Int) -> Double {
        let span = 360.0 / Double(max(1, count))
        return -90.0 + Double(index) * span
    }

    static func midAngleDegrees(index: Int, count: Int) -> Double {
        let span = 360.0 / Double(max(1, count))
        return -90.0 + (Double(index) + 0.5) * span
    }

    static func iconPosition(index: Int, count: Int, radius: CGFloat, center: CGPoint) -> CGPoint {
        let rad = midAngleDegrees(index: index, count: count) * .pi / 180.0
        return CGPoint(
            x: center.x + cos(rad) * radius,
            y: center.y + sin(rad) * radius
        )
    }
}

/// Classic annular wedge slice between innerRadius and outerRadius.
struct AnnularWedgeShape: Shape {
    var startAngle: Angle
    var endAngle: Angle
    var innerRadius: CGFloat
    var outerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.addArc(center: center, radius: outerRadius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        path.addArc(center: center, radius: innerRadius, startAngle: endAngle, endAngle: startAngle, clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// Rounded annular tile with angular gap between tiles and open center (Glass style).
struct RoundedAnnularTileShape: Shape {
    var startAngle: Angle
    var endAngle: Angle
    var innerRadius: CGFloat
    var outerRadius: CGFloat
    var gap: CGFloat = 3.5
    var cornerRadius: CGFloat = 10

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let halfGapOuter = Double(gap / max(1, outerRadius)) * 0.55
        let halfGapInner = Double(gap / max(1, innerRadius)) * 0.55

        let a1Out = startAngle.radians + halfGapOuter
        let a2Out = endAngle.radians - halfGapOuter
        let a1In = startAngle.radians + halfGapInner
        let a2In = endAngle.radians - halfGapInner

        let cr = min(cornerRadius, (outerRadius - innerRadius) * 0.28)
        let crOutAngle = Double(cr / max(1, outerRadius))
        let crInAngle = Double(cr / max(1, innerRadius))

        func pt(_ r: CGFloat, _ a: Double) -> CGPoint {
            CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
        }

        var p = Path()
        let pOutStart = pt(outerRadius, a1Out + crOutAngle)
        p.move(to: pOutStart)
        p.addArc(
            center: center,
            radius: outerRadius,
            startAngle: .radians(a1Out + crOutAngle),
            endAngle: .radians(a2Out - crOutAngle),
            clockwise: false
        )
        p.addQuadCurve(to: pt(outerRadius - cr, a2Out), control: pt(outerRadius, a2Out))
        p.addLine(to: pt(innerRadius + cr, a2In))
        p.addQuadCurve(to: pt(innerRadius, a2In - crInAngle), control: pt(innerRadius, a2In))
        p.addArc(
            center: center,
            radius: innerRadius,
            startAngle: .radians(a2In - crInAngle),
            endAngle: .radians(a1In + crInAngle),
            clockwise: true
        )
        p.addQuadCurve(to: pt(innerRadius + cr, a1In), control: pt(innerRadius, a1In))
        p.addLine(to: pt(outerRadius - cr, a1Out))
        p.addQuadCurve(to: pOutStart, control: pt(outerRadius, a1Out))
        p.closeSubpath()
        return p
    }
}

enum LiquidRingPathBuilder {
    static func makePath(
        center: CGPoint,
        baseRadius: CGFloat,
        bulgeAngleRadians: Double,
        bulgeAmount: Double,
        maxBulge: CGFloat = 24
    ) -> Path {
        let steps = 160
        var path = Path()
        for i in 0...steps {
            let theta = (Double(i) / Double(steps)) * 2.0 * .pi
            var diff = theta - bulgeAngleRadians
            diff = atan2(sin(diff), cos(diff))

            let gauss = exp(-pow(diff / 0.38, 2.0))
            let r = baseRadius + CGFloat(gauss * bulgeAmount) * maxBulge
            let x = center.x + cos(theta) * r
            let y = center.y + sin(theta) * r
            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        path.closeSubpath()
        return path
    }
}

/// Parametric organic outer contour with animated Gaussian metaball bulge toward the hovered slice.
struct LiquidRingOuterShape: Shape {
    var baseRadius: CGFloat
    var bulgeAngleRadians: Double
    var bulgeAmount: Double // 0...1
    var maxBulge: CGFloat = 24

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(bulgeAngleRadians, bulgeAmount) }
        set {
            bulgeAngleRadians = newValue.first
            bulgeAmount = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        LiquidRingPathBuilder.makePath(
            center: CGPoint(x: rect.midX, y: rect.midY),
            baseRadius: baseRadius,
            bulgeAngleRadians: bulgeAngleRadians,
            bulgeAmount: bulgeAmount,
            maxBulge: maxBulge
        )
    }
}

/// Fine radial tick marks around the active slice in Mono style.
struct MonoTickMarksShape: Shape {
    var centerAngleRadians: Double
    var innerRadius: CGFloat
    var outerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        let offsets: [Double] = [-0.22, 0.22]
        for off in offsets {
            let a = centerAngleRadians + off
            let p1 = CGPoint(x: center.x + cos(a) * innerRadius, y: center.y + sin(a) * innerRadius)
            let p2 = CGPoint(x: center.x + cos(a) * outerRadius, y: center.y + sin(a) * outerRadius)
            path.move(to: p1)
            path.addLine(to: p2)
        }
        return path
    }
}
