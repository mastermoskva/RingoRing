import AppKit
import SwiftUI

struct RingOverlayView: View {
    let slices: [RingSlice]
    let hoveredIndex: Int?
    let style: RingStyle
    let material: RingMaterial
    let accentColor: Color
    let centerTitle: String
    let centerSubtitle: String
    let isSubring: Bool
    let isStarter: Bool
    var showOuterLabels: Bool = false
    var useOfflineMaterialFallback: Bool = false
    var continuousBulgeAngle: Double? = nil
    var bulgeAmountOverride: Double? = nil
    var isPresented: Bool = true
    var onSelectSlice: ((Int) -> Void)? = nil
    var onHoverSlice: ((Int?) -> Void)? = nil
    var onBack: (() -> Void)? = nil

    private let canvasSize: CGFloat = 340
    private let outerRadius: CGFloat = 128
    private let innerRadius: CGFloat = 44

    private var activeSlice: RingSlice? {
        guard let idx = hoveredIndex, idx >= 0 && idx < slices.count else { return nil }
        return slices[idx]
    }

    private var baseFillColor: Color {
        switch material {
        case .clear:
            return Color.white.opacity(0.18)
        case .frosted:
            return Color(red: 0.14, green: 0.14, blue: 0.16).opacity(0.84)
        case .solid:
            return Color(red: 0.135, green: 0.135, blue: 0.15)
        }
    }

    private var centerFillColor: Color {
        switch material {
        case .clear:
            return Color(red: 0.36, green: 0.38, blue: 0.40).opacity(0.76)
        case .frosted:
            return Color(red: 0.10, green: 0.10, blue: 0.12).opacity(0.92)
        case .solid:
            return Color(red: 0.10, green: 0.10, blue: 0.115)
        }
    }

    private var borderStrokeColor: Color {
        switch material {
        case .clear: return Color.white.opacity(0.55)
        case .frosted: return Color.white.opacity(0.14)
        case .solid: return Color.white.opacity(0.09)
        }
    }

    private var dividerColor: Color {
        switch material {
        case .clear: return Color.black.opacity(0.16)
        case .frosted: return Color.white.opacity(0.08)
        case .solid: return Color.white.opacity(0.07)
        }
    }

    private var iconBaseColor: Color {
        switch material {
        case .clear: return Color.white.opacity(0.95)
        case .frosted, .solid: return Color.white.opacity(0.88)
        }
    }

    var body: some View {
        ZStack {
            switch style {
            case .ring:
                classicRingBody
            case .solar:
                solarRingBody
            case .glass:
                glassRingBody
            case .liquid:
                liquidRingBody
            case .mono:
                monoRingBody
            }

            if showOuterLabels {
                outerLabelsOverlay
            }
        }
        .frame(width: canvasSize, height: canvasSize)
        .scaleEffect(isPresented ? 1.0 : 0.90)
        .animation(.spring(response: 0.22, dampingFraction: 0.80), value: isPresented)
        .contentShape(Rectangle())
    }

    // MARK: - 1. Ring Style (Classic Segmented Wheel)

    private var classicRingBody: some View {
        let count = max(1, slices.count)
        let center = CGPoint(x: canvasSize / 2, y: canvasSize / 2)
        return ZStack {
            // Backdrop circle with material
            materialCircle(radius: outerRadius)
                .shadow(color: Color.black.opacity(0.32), radius: 18, x: 0, y: 10)

            // Active wedge highlight
            if let idx = hoveredIndex, idx < slices.count {
                let start = Angle.degrees(RingAngleMath.startAngleDegrees(index: idx, count: count))
                let end = Angle.degrees(RingAngleMath.startAngleDegrees(index: idx + 1, count: count))
                AnnularWedgeShape(startAngle: start, endAngle: end, innerRadius: innerRadius, outerRadius: outerRadius)
                    .fill(accentColor.opacity(material == .clear ? 0.42 : 0.28))
                    .animation(.easeOut(duration: 0.12), value: hoveredIndex)
            }

            // Crisp radial dividers
            radialDividers(count: count, innerR: innerRadius, outerR: outerRadius)

            // Outer rim stroke
            Circle()
                .strokeBorder(borderStrokeColor, lineWidth: 1.2)
                .frame(width: outerRadius * 2, height: outerRadius * 2)

            // Icons
            ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
                let pos = RingAngleMath.iconPosition(index: idx, count: count, radius: (innerRadius + outerRadius) / 2, center: center)
                let isHovered = hoveredIndex == idx
                sliceIcon(slice: slice, isHovered: isHovered, activeColor: accentColor, inactiveColor: iconBaseColor)
                    .position(pos)
                    .onTapGesture { onSelectSlice?(idx) }
            }

            // Center hub
            centerHubView(radius: innerRadius, showActionCount: false)
        }
    }

    // MARK: - 2. Solar Style (Orbiting Spheres)

    private var solarRingBody: some View {
        let count = max(1, slices.count)
        let center = CGPoint(x: canvasSize / 2, y: canvasSize / 2)
        let orbitRadius: CGFloat = 94
        let orbSize: CGFloat = 52

        return ZStack {
            // Orbiting spheres
            ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
                let pos = RingAngleMath.iconPosition(index: idx, count: count, radius: orbitRadius, center: center)
                let isHovered = hoveredIndex == idx
                ZStack {
                    materialCircle(radius: orbSize / 2)
                    if isHovered {
                        Circle()
                            .fill(accentColor.opacity(0.32))
                            .frame(width: orbSize, height: orbSize)
                    }
                    Circle()
                        .strokeBorder(isHovered ? accentColor.opacity(0.65) : borderStrokeColor, lineWidth: 1)
                        .frame(width: orbSize, height: orbSize)
                    sliceIcon(slice: slice, isHovered: isHovered, activeColor: accentColor, inactiveColor: iconBaseColor, size: 17)
                }
                .scaleEffect(isHovered ? 1.11 : 1.0)
                .shadow(color: isHovered ? accentColor.opacity(0.50) : Color.black.opacity(0.26), radius: isHovered ? 14 : 8, x: 0, y: 4)
                .animation(.spring(response: 0.18, dampingFraction: 0.90), value: isHovered)
                .position(pos)
                .onTapGesture { onSelectSlice?(idx) }
            }

            // Larger central planet hub
            centerHubView(radius: 48, showActionCount: false)
                .shadow(color: Color.black.opacity(0.34), radius: 14, x: 0, y: 6)
        }
    }

    // MARK: - 3. Glass Style (Rounded Tiles, Open Center, Floating Pill)

    private var glassRingBody: some View {
        let count = max(1, slices.count)
        let center = CGPoint(x: canvasSize / 2, y: canvasSize / 2)
        let tileInner: CGFloat = 48
        let tileOuter: CGFloat = outerRadius

        return ZStack {
            ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
                let start = Angle.degrees(RingAngleMath.startAngleDegrees(index: idx, count: count))
                let end = Angle.degrees(RingAngleMath.startAngleDegrees(index: idx + 1, count: count))
                let isHovered = hoveredIndex == idx
                let tileShape = RoundedAnnularTileShape(
                    startAngle: start,
                    endAngle: end,
                    innerRadius: tileInner,
                    outerRadius: tileOuter,
                    gap: 3.5,
                    cornerRadius: 10
                )

                ZStack {
                    materialFill(for: tileShape)
                    tileShape
                        .fill(accentColor)
                        .opacity(isHovered ? 1.0 : 0.0)
                        .shadow(color: isHovered ? accentColor.opacity(0.45) : .clear, radius: 12, x: 0, y: 3)
                    tileShape
                        .stroke(isHovered ? Color.white.opacity(0.35) : borderStrokeColor, lineWidth: 1)
                }
                .scaleEffect(isHovered ? 1.02 : 1.0)
                .animation(.spring(response: 0.16, dampingFraction: 0.92), value: isHovered)
                .onTapGesture { onSelectSlice?(idx) }

                let pos = RingAngleMath.iconPosition(index: idx, count: count, radius: (tileInner + tileOuter) / 2, center: center)
                let hoveredIconColor = accentColor.isLightColor ? Color.black.opacity(0.88) : Color.white
                sliceIcon(slice: slice, isHovered: isHovered, activeColor: hoveredIconColor, inactiveColor: iconBaseColor, size: 18)
                    .position(pos)
                    .allowsHitTesting(false)
            }

            // Open center with floating dark pill badge (exact Luma Ring Glass look)
            VStack(spacing: 2) {
                if let slice = activeSlice {
                    Text(slice.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                } else {
                    Text(isSubring ? "Назад" : centerTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(Color(red: 0.11, green: 0.11, blue: 0.125).opacity(0.95))
                    .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.8))
                    .shadow(color: Color.black.opacity(0.32), radius: 8, x: 0, y: 3)
            )
            .onTapGesture {
                if isSubring { onBack?() }
            }
        }
    }

    // MARK: - 4. Liquid Style (Zero-lag Single-Canvas Fluid Rim Bulge)

    private var liquidRingBody: some View {
        let count = max(1, slices.count)
        let center = CGPoint(x: canvasSize / 2, y: canvasSize / 2)
        let fallbackAngle: Double = {
            if let idx = hoveredIndex, idx < count {
                return RingAngleMath.midAngleDegrees(index: idx, count: count) * .pi / 180.0
            }
            return -Double.pi / 2.0
        }()
        let targetAngle = continuousBulgeAngle ?? fallbackAngle
        let targetBulge = bulgeAmountOverride ?? (hoveredIndex != nil ? 1.0 : 0.0)

        return ZStack {
            // Single atomic Animatable Canvas: outer contour, glow, dividers & rim animate in 100% frame lock!
            LiquidRingBodyLayer(
                bulgeAngle: targetAngle,
                bulgeAmount: targetBulge,
                sliceCount: count,
                innerRadius: innerRadius,
                outerRadius: outerRadius,
                maxBulge: 24,
                material: material,
                accentColor: accentColor,
                isStarter: isStarter,
                dividerColor: dividerColor,
                borderStrokeColor: borderStrokeColor
            )
            .shadow(color: Color.black.opacity(0.32), radius: 16, x: 0, y: 8)
            .animation(.spring(response: 0.22, dampingFraction: 0.92), value: targetAngle)
            .animation(.spring(response: 0.22, dampingFraction: 0.92), value: targetBulge)

            // Icons (animated independently without affecting center text)
            ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
                let isHovered = hoveredIndex == idx
                let pos = RingAngleMath.iconPosition(
                    index: idx,
                    count: count,
                    radius: isHovered ? ((innerRadius + outerRadius) / 2 + 6) : (innerRadius + outerRadius) / 2,
                    center: center
                )
                sliceIcon(slice: slice, isHovered: isHovered, activeColor: .white, inactiveColor: iconBaseColor)
                    .shadow(color: isHovered ? accentColor.opacity(0.65) : .clear, radius: 5)
                    .position(pos)
                    .animation(.spring(response: 0.18, dampingFraction: 0.92), value: isHovered)
                    .onTapGesture { onSelectSlice?(idx) }
            }

            centerHubView(radius: innerRadius, showActionCount: false)
        }
    }

    // MARK: - 5. Mono Style (Bare Icons & Fine Radial Ticks)

    private var monoRingBody: some View {
        let count = max(1, slices.count)
        let center = CGPoint(x: canvasSize / 2, y: canvasSize / 2)

        return ZStack {
            materialCircle(radius: outerRadius + 4)
                .shadow(color: Color.black.opacity(0.32), radius: 18, x: 0, y: 10)

            Circle()
                .strokeBorder(borderStrokeColor, lineWidth: 1)
                .frame(width: (outerRadius + 4) * 2, height: (outerRadius + 4) * 2)

            // Active sector minimal radial tick marks on outer rim
            if let idx = hoveredIndex, idx < count {
                let rad = RingAngleMath.midAngleDegrees(index: idx, count: count) * .pi / 180.0
                MonoTickMarksShape(centerAngleRadians: rad, innerRadius: outerRadius - 10, outerRadius: outerRadius - 1)
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .animation(.easeOut(duration: 0.14), value: hoveredIndex)
            }

            // Icons without wedge background fill
            ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
                let pos = RingAngleMath.iconPosition(index: idx, count: count, radius: (innerRadius + outerRadius) / 2 + 4, center: center)
                let isHovered = hoveredIndex == idx
                sliceIcon(slice: slice, isHovered: isHovered, activeColor: accentColor, inactiveColor: iconBaseColor, size: 19)
                    .scaleEffect(isHovered ? 1.15 : 1.0)
                    .animation(.spring(response: 0.2, dampingFraction: 0.75), value: isHovered)
                    .position(pos)
                    .onTapGesture { onSelectSlice?(idx) }
            }

            // Thin hairline center circle with title + "N actions"
            ZStack {
                Circle()
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                    .frame(width: (innerRadius + 8) * 2, height: (innerRadius + 8) * 2)
                centerHubContent(showActionCount: true)
            }
            .onTapGesture {
                if isSubring { onBack?() }
            }
        }
    }

    // MARK: - Shared Building Blocks

    @ViewBuilder
    private func materialCircle(radius: CGFloat) -> some View {
        let shape = Circle()
        materialFill(for: shape)
            .frame(width: radius * 2, height: radius * 2)
    }

    @ViewBuilder
    private func materialFill<S: Shape>(for shape: S) -> some View {
        ZStack {
            if material != .solid && !useOfflineMaterialFallback {
                RingVisualEffectView(
                    material: material == .clear ? .popover : .hudWindow,
                    blendingMode: .behindWindow,
                    state: .active
                )
                .clipShape(shape)
            } else if material == .clear {
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.32), Color(white: 0.78).opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            } else if material == .frosted {
                shape.fill(Color(red: 0.15, green: 0.15, blue: 0.17).opacity(0.86))
            }

            shape.fill(baseFillColor)
        }
    }

    private func radialDividers(count: Int, innerR: CGFloat, outerR: CGFloat) -> some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for i in 0..<count {
                let rad = RingAngleMath.startAngleDegrees(index: i, count: count) * .pi / 180.0
                var line = Path()
                line.move(to: CGPoint(x: center.x + cos(rad) * innerR, y: center.y + sin(rad) * innerR))
                line.addLine(to: CGPoint(x: center.x + cos(rad) * outerR, y: center.y + sin(rad) * outerR))
                ctx.stroke(line, with: .color(dividerColor), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
    }

    private func centerHubView(radius: CGFloat, showActionCount: Bool) -> some View {
        ZStack {
            Circle()
                .fill(centerFillColor)
                .frame(width: radius * 2, height: radius * 2)
            Circle()
                .strokeBorder(Color.white.opacity(material == .clear ? 0.35 : 0.12), lineWidth: 1)
                .frame(width: radius * 2, height: radius * 2)
            centerHubContent(showActionCount: showActionCount)
                .frame(width: radius * 1.78)
                .transaction { $0.animation = nil }
        }
        .transaction { $0.animation = nil }
        .onTapGesture {
            if isSubring { onBack?() }
        }
    }

    @ViewBuilder
    private func centerHubContent(showActionCount: Bool) -> some View {
        VStack(spacing: 2) {
            if let slice = activeSlice {
                if isStarter {
                    Text("⌥ ⌘")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
                Text(slice.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if showActionCount {
                    Text("\(slices.count) действий")
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.48))
                }
            } else if isSubring {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Text("Назад")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            } else {
                Text(centerTitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.68))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(centerSubtitle)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 6)
        .transaction { $0.animation = nil }
    }

    @MainActor
    private static var appIconCache: [String: NSImage] = [:]

    @MainActor
    private static func cachedAppIcon(for path: String) -> NSImage? {
        if let cached = appIconCache[path] { return cached }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: path)
        appIconCache[path] = icon
        return icon
    }

    @ViewBuilder
    private func sliceIcon(slice: RingSlice, isHovered: Bool, activeColor: Color, inactiveColor: Color, size: CGFloat = 18) -> some View {
        if slice.kind == .app, let path = slice.payload, let icon = Self.cachedAppIcon(for: path) {
            Image(nsImage: icon)
                .resizable()
                .scaledToFit()
                .frame(width: size + 4, height: size + 4)
        } else {
            Image(systemName: slice.sfSymbol)
                .font(.system(size: size, weight: isHovered ? .semibold : .regular))
                .foregroundStyle(isHovered ? activeColor : inactiveColor)
        }
    }

    private var outerLabelsOverlay: some View {
        let count = max(1, slices.count)
        let center = CGPoint(x: canvasSize / 2, y: canvasSize / 2)
        return ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
            let rad = RingAngleMath.midAngleDegrees(index: idx, count: count) * .pi / 180.0
            let extraX = abs(cos(rad)) * 18
            let pos = CGPoint(
                x: center.x + cos(rad) * (outerRadius + 24 + extraX),
                y: center.y + sin(rad) * (outerRadius + 24)
            )
            let isHovered = hoveredIndex == idx
            Text(slice.title)
                .font(.system(size: 11, weight: isHovered ? .semibold : .regular))
                .foregroundStyle(isHovered ? Color.primary : Color.secondary)
                .lineLimit(1)
                .fixedSize()
                .position(pos)
                .allowsHitTesting(false)
        }
    }
}

/// Atomic single-Canvas Animatable view for Liquid style so contour, glow, dividers & rim never desync.
private struct LiquidRingBodyLayer: View, Animatable {
    var bulgeAngle: Double
    var bulgeAmount: Double
    let sliceCount: Int
    let innerRadius: CGFloat
    let outerRadius: CGFloat
    let maxBulge: CGFloat
    let material: RingMaterial
    let accentColor: Color
    let isStarter: Bool
    let dividerColor: Color
    let borderStrokeColor: Color

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(bulgeAngle, bulgeAmount) }
        set {
            bulgeAngle = newValue.first
            bulgeAmount = newValue.second
        }
    }

    var body: some View {
        Canvas { ctx, size in
            var context = ctx
            drawLiquid(in: &context, size: size)
        }
        .allowsHitTesting(false)
    }

    private func drawLiquid(in ctx: inout GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let path = LiquidRingPathBuilder.makePath(
            center: center,
            baseRadius: outerRadius,
            bulgeAngleRadians: bulgeAngle,
            bulgeAmount: bulgeAmount,
            maxBulge: maxBulge
        )

        fillBase(in: &ctx, path: path, center: center)
        drawClippedInterior(in: &ctx, path: path, center: center)
        ctx.stroke(path, with: .color(borderStrokeColor), lineWidth: 1.1)
    }

    private func fillBase(in ctx: inout GraphicsContext, path: Path, center: CGPoint) {
        switch material {
        case .clear:
            let grad = Gradient(colors: [Color.white.opacity(0.42), Color(white: 0.72).opacity(0.36)])
            let start = CGPoint(x: center.x - outerRadius, y: center.y - outerRadius)
            let end = CGPoint(x: center.x + outerRadius, y: center.y + outerRadius)
            ctx.fill(path, with: .linearGradient(grad, startPoint: start, endPoint: end))
        case .frosted:
            ctx.fill(path, with: .color(Color(red: 0.13, green: 0.135, blue: 0.16).opacity(0.90)))
        case .solid:
            ctx.fill(path, with: .color(Color(red: 0.135, green: 0.135, blue: 0.15)))
        }
    }

    private func drawClippedInterior(in ctx: inout GraphicsContext, path: Path, center: CGPoint) {
        ctx.drawLayer { layerCtx in
            layerCtx.clip(to: path)

            if bulgeAmount > 0.01 {
                let glowRadius: CGFloat = outerRadius - 6.0 + CGFloat(bulgeAmount) * 6.0
                let gx: CGFloat = center.x + CGFloat(cos(bulgeAngle)) * glowRadius
                let gy: CGFloat = center.y + CGFloat(sin(bulgeAngle)) * glowRadius
                let glowCenter = CGPoint(x: gx, y: gy)
                let glowColors: [Color]
                if isStarter {
                    glowColors = [
                        accentColor.opacity(0.75 * bulgeAmount),
                        Color.purple.opacity(0.45 * bulgeAmount),
                        Color.clear
                    ]
                } else {
                    glowColors = [
                        accentColor.opacity(0.72 * bulgeAmount),
                        accentColor.opacity(0.24 * bulgeAmount),
                        Color.clear
                    ]
                }
                layerCtx.fill(
                    path,
                    with: .radialGradient(
                        Gradient(colors: glowColors),
                        center: glowCenter,
                        startRadius: 4,
                        endRadius: 92
                    )
                )
            }

            let maxLineR: CGFloat = outerRadius + maxBulge + 6.0
            for i in 0..<sliceCount {
                let rad = RingAngleMath.startAngleDegrees(index: i, count: sliceCount) * .pi / 180.0
                let cosR = CGFloat(cos(rad))
                let sinR = CGFloat(sin(rad))
                var line = Path()
                line.move(to: CGPoint(x: center.x + cosR * innerRadius, y: center.y + sinR * innerRadius))
                line.addLine(to: CGPoint(x: center.x + cosR * maxLineR, y: center.y + sinR * maxLineR))
                layerCtx.stroke(line, with: .color(dividerColor), lineWidth: 1)
            }
        }
    }
}
