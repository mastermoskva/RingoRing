#!/usr/bin/env python3
import math
import os
import shutil
import struct
import subprocess
import tempfile
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES_DIR = os.path.join(ROOT, "Sources", "LumaRing", "Resources")
APP_RES_DIR = os.path.join(ROOT, "Resources")
os.makedirs(RES_DIR, exist_ok=True)
os.makedirs(APP_RES_DIR, exist_ok=True)


def write_wav_and_convert_caf(samples, sample_rate, out_caf_path):
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
        wav_path = tf.name
    try:
        with wave.open(wav_path, "wb") as wf:
            wf.setnchannels(1)
            wf.setsampwidth(2)
            wf.setframerate(sample_rate)
            pcm = bytearray()
            for s in samples:
                clamped = max(-1.0, min(1.0, s))
                pcm += struct.pack("<h", int(clamped * 32767.0))
            wf.writeframes(bytes(pcm))
        subprocess.run(
            ["/usr/bin/afconvert", "-f", "caff", "-d", "LEI16", wav_path, out_caf_path],
            check=True,
        )
    finally:
        if os.path.exists(wav_path):
            os.remove(wav_path)


def generate_hover_sounds():
    sr = 44100

    # 1. Crisp: short 18ms percussive click (~2800Hz + high harmonic transient)
    n_crisp = int(sr * 0.018)
    crisp = []
    for i in range(n_crisp):
        t = i / sr
        env = math.exp(-t * 260.0)
        sig = (
            0.55 * math.sin(2 * math.pi * 2800.0 * t)
            + 0.30 * math.sin(2 * math.pi * 4300.0 * t)
            + 0.15 * math.sin(2 * math.pi * 1400.0 * t)
        )
        crisp.append(0.32 * env * sig)
    write_wav_and_convert_caf(crisp, sr, os.path.join(RES_DIR, "RingHoverCrisp.caf"))

    # 2. Soft: warm 28ms sine glide 620 -> 480 Hz
    n_soft = int(sr * 0.028)
    soft = []
    phase = 0.0
    for i in range(n_soft):
        t = i / sr
        frac = i / max(1, n_soft - 1)
        freq = 620.0 - 140.0 * frac
        phase += 2 * math.pi * freq / sr
        env = math.sin(math.pi * frac) ** 1.4
        soft.append(0.28 * env * math.sin(phase))
    write_wav_and_convert_caf(soft, sr, os.path.join(RES_DIR, "RingHoverSoft.caf"))

    # 3. Drip: 45ms water droplet upward chirp 520 -> 1350 Hz
    n_drip = int(sr * 0.045)
    drip = []
    phase = 0.0
    for i in range(n_drip):
        t = i / sr
        frac = i / max(1, n_drip - 1)
        freq = 520.0 + 830.0 * (frac ** 1.6)
        phase += 2 * math.pi * freq / sr
        env = math.sin(math.pi * min(1.0, frac * 1.1)) * math.exp(-t * 48.0)
        drip.append(0.32 * env * math.sin(phase))
    write_wav_and_convert_caf(drip, sr, os.path.join(RES_DIR, "RingHoverDrip.caf"))

    # 4. Drop: 40ms deep downward pitch 700 -> 320 Hz
    n_drop = int(sr * 0.040)
    drop = []
    phase = 0.0
    for i in range(n_drop):
        t = i / sr
        frac = i / max(1, n_drop - 1)
        freq = 700.0 - 380.0 * (frac ** 0.85)
        phase += 2 * math.pi * freq / sr
        env = (1.0 - frac) * math.exp(-t * 32.0) * min(1.0, i / 45.0)
        drop.append(0.32 * env * math.sin(phase))
    write_wav_and_convert_caf(drop, sr, os.path.join(RES_DIR, "RingHoverDrop.caf"))


def generate_app_icon():
    swift_code = r'''
import AppKit
import CoreGraphics
import Foundation

let outDir = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]

/// Builds a smooth, symmetric Apple-style cat-eared ring silhouette (outer contour + inner ring hole via even-odd).
func makeCatRingPath(cx: CGFloat, cy: CGFloat, outerR: CGFloat, innerR: CGFloat) -> CGPath {
    let path = CGMutablePath()

    // Outer circle
    let outerCircle = CGRect(x: cx - outerR, y: cy - outerR, width: outerR * 2, height: outerR * 2)
    path.addEllipse(in: outerCircle)

    // Helper to add a smooth rounded cat ear (always CCW winding so non-zero clip union is 100% solid)
    func addEar(sign: CGFloat) {
        let baseOuterAngle: CGFloat = sign < 0 ? (150.0 * .pi / 180.0) : (30.0 * .pi / 180.0)
        let baseInnerAngle: CGFloat = sign < 0 ? (104.0 * .pi / 180.0) : (76.0 * .pi / 180.0)

        let pBaseOut = CGPoint(x: cx + cos(baseOuterAngle) * (outerR * 0.96), y: cy + sin(baseOuterAngle) * (outerR * 0.96))
        let pBaseIn  = CGPoint(x: cx + cos(baseInnerAngle) * (outerR * 0.96), y: cy + sin(baseInnerAngle) * (outerR * 0.96))
        let tip = CGPoint(x: cx + sign * (outerR * 0.72), y: cy + outerR * 1.18)

        let cOut1 = CGPoint(x: cx + sign * (outerR * 0.98), y: cy + outerR * 0.78)
        let cOut2 = CGPoint(x: cx + sign * (outerR * 0.90), y: cy + outerR * 1.14)
        let cIn1  = CGPoint(x: cx + sign * (outerR * 0.54), y: cy + outerR * 1.22)
        let cIn2  = CGPoint(x: cx + sign * (outerR * 0.34), y: cy + outerR * 1.02)
        let pCenter = CGPoint(x: cx + sign * outerR * 0.42, y: cy + outerR * 0.48)

        let ear = CGMutablePath()
        if sign > 0 {
            ear.move(to: pBaseOut)
            ear.addCurve(to: tip, control1: cOut1, control2: cOut2)
            ear.addCurve(to: pBaseIn, control1: cIn1, control2: cIn2)
            ear.addLine(to: pCenter)
            ear.closeSubpath()
        } else {
            // Reverse traversal for left ear so winding matches CCW ellipse
            ear.move(to: pBaseIn)
            ear.addCurve(to: tip, control1: cIn2, control2: cIn1)
            ear.addCurve(to: pBaseOut, control1: cOut2, control2: cOut1)
            ear.addLine(to: pCenter)
            ear.closeSubpath()
        }
        path.addPath(ear)
    }

    addEar(sign: -1)
    addEar(sign: 1)

    return path
}

func makeInnerEarTriangle(cx: CGFloat, cy: CGFloat, outerR: CGFloat, sign: CGFloat) -> CGPath {
    let p = CGMutablePath()
    let tip = CGPoint(x: cx + sign * outerR * 0.67, y: cy + outerR * 1.01)
    let bOut = CGPoint(x: cx + sign * outerR * 0.74, y: cy + outerR * 0.69)
    let bIn = CGPoint(x: cx + sign * outerR * 0.44, y: cy + outerR * 0.84)

    let midOut = CGPoint(x: (tip.x + bOut.x) / 2, y: (tip.y + bOut.y) / 2)
    let midIn = CGPoint(x: (tip.x + bIn.x) / 2, y: (tip.y + bIn.y) / 2)
    let midBase = CGPoint(x: (bOut.x + bIn.x) / 2, y: (bOut.y + bIn.y) / 2)

    p.move(to: midOut)
    p.addQuadCurve(to: midIn, control: tip)
    p.addQuadCurve(to: midBase, control: bIn)
    p.addQuadCurve(to: midOut, control: bOut)
    p.closeSubpath()
    return p
}

func drawIcon(px: Int) -> CGImage {
    let s = CGFloat(px)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = s * 0.06
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let squircle = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Soft outer macOS icon drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.016), blur: s * 0.04, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.32))
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.11, green: 0.12, blue: 0.16, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Deep Apple Space-Graphite / Titanium gradient
    let bgGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.18, green: 0.195, blue: 0.245, alpha: 1.0),
            CGColor(red: 0.11, green: 0.12, blue: 0.155, alpha: 1.0),
            CGColor(red: 0.065, green: 0.072, blue: 0.098, alpha: 1.0)
        ] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: rect.midX, y: rect.maxY),
        end: CGPoint(x: rect.midX, y: rect.minY),
        options: []
    )

    // Top soft studio sheen
    let sheenGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.16),
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        sheenGrad,
        startCenter: CGPoint(x: rect.midX, y: rect.maxY),
        startRadius: 0,
        endCenter: CGPoint(x: rect.midX, y: rect.maxY * 0.78),
        endRadius: rect.width * 0.72,
        options: []
    )

    let cx = rect.midX
    let cy = rect.midY - rect.height * 0.045
    let outerR = rect.width * 0.275
    let innerR = rect.width * 0.158

    // Warm subtle ambient glow behind the ring
    let glowGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1.0, green: 0.68, blue: 0.25, alpha: 0.28),
            CGColor(red: 1.0, green: 0.50, blue: 0.15, alpha: 0.08),
            CGColor(red: 1.0, green: 0.50, blue: 0.15, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 0.52, 1.0]
    )!
    ctx.drawRadialGradient(
        glowGrad,
        startCenter: CGPoint(x: cx, y: cy),
        startRadius: 0,
        endCenter: CGPoint(x: cx, y: cy),
        endRadius: outerR * 1.85,
        options: []
    )

    // Render the sculptural cat-ring shape into a transparency layer so the center hole punches cleanly!
    let catShape = makeCatRingPath(cx: cx, cy: cy, outerR: outerR, innerR: innerR)

    // 1) Drop shadow of the ring+ears
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.02), blur: s * 0.055, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.55))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)

    // Fill outer silhouette with lustrous Apple pearl-to-amber gradient
    ctx.saveGState()
    ctx.addPath(catShape)
    ctx.clip()
    let ringGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1.00, green: 0.99, blue: 0.97, alpha: 1.0),  // luminous pearl top
            CGColor(red: 0.99, green: 0.87, blue: 0.65, alpha: 1.0),  // warm champagne mid
            CGColor(red: 0.98, green: 0.62, blue: 0.18, alpha: 1.0)   // rich Apple amber bottom
        ] as CFArray,
        locations: [0.0, 0.52, 1.0]
    )!
    ctx.drawLinearGradient(
        ringGrad,
        start: CGPoint(x: cx, y: cy + outerR * 1.25),
        end: CGPoint(x: cx, y: cy - outerR * 1.05),
        options: []
    )
    ctx.restoreGState()

    // Subtle soft inner ear recesses (warm coral-amber tint)
    ctx.saveGState()
    ctx.setFillColor(CGColor(red: 0.18, green: 0.14, blue: 0.16, alpha: 0.24))
    ctx.addPath(makeInnerEarTriangle(cx: cx, cy: cy, outerR: outerR, sign: -1))
    ctx.addPath(makeInnerEarTriangle(cx: cx, cy: cy, outerR: outerR, sign: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Punch clean circular ring hole in the middle
    ctx.saveGState()
    ctx.setBlendMode(.clear)
    let innerRect = CGRect(x: cx - innerR, y: cy - innerR, width: innerR * 2, height: innerR * 2)
    ctx.fillEllipse(in: innerRect)
    ctx.restoreGState()

    // Crisp specular rim around inner hole
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.45))
    ctx.setLineWidth(max(1.0, s * 0.008))
    ctx.strokeEllipse(in: innerRect.insetBy(dx: -s * 0.004, dy: -s * 0.004))
    ctx.restoreGState()

    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // Crisp glass rim border on squircle
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.20))
    ctx.setLineWidth(max(1.0, s * 0.014))
    ctx.strokePath()
    ctx.restoreGState()

    return ctx.makeImage()!
}

for (px, name) in sizes {
    let img = drawIcon(px: px)
    let rep = NSBitmapImageRep(cgImage: img)
    if let data = rep.representation(using: .png, properties: [:]) {
        let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
        try! data.write(to: url)
    }
}
'''
    tmp_dir = tempfile.mkdtemp(prefix="ringoring_icon_")
    iconset_dir = os.path.join(tmp_dir, "AppIcon.iconset")
    os.makedirs(iconset_dir, exist_ok=True)
    swift_file = os.path.join(tmp_dir, "gen_icon.swift")
    try:
        with open(swift_file, "w") as f:
            f.write(swift_code)
        subprocess.run(["/usr/bin/swift", swift_file, iconset_dir], check=True)
        icns_out = os.path.join(APP_RES_DIR, "AppIcon.icns")
        subprocess.run(["/usr/bin/iconutil", "-c", "icns", iconset_dir, "-o", icns_out], check=True)
        # Keep a crisp 512px PNG inside Resources for About / Onboarding views
        shutil.copy2(os.path.join(iconset_dir, "icon_512x512.png"), os.path.join(RES_DIR, "AppMascot.png"))
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)


if __name__ == "__main__":
    print("Generating hover sounds (.caf)...")
    generate_hover_sounds()
    print("Generating AppIcon.icns and AppMascot.png...")
    generate_app_icon()
    print("Assets generated successfully.")
