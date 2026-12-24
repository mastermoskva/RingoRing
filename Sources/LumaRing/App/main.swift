import AppKit
import Foundation

let args = CommandLine.arguments
if let idx = args.firstIndex(of: "--render-preview"), idx + 1 < args.count {
    let outDir = args[idx + 1]
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        UIPreviewRenderer.renderAll(to: outDir)
    }
    exit(0)
}

if let idx = args.firstIndex(of: "--render-motion"), idx + 1 < args.count {
    let outMP4 = args[idx + 1]
    var audioPath: String? = nil
    if let aIdx = args.firstIndex(of: "--audio"), aIdx + 1 < args.count {
        audioPath = args[aIdx + 1]
    }
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        MotionPromoRenderer.render(to: outMP4, audioPath: audioPath)
    }
    exit(0)
}

if let idx = args.firstIndex(of: "--render-web-keyframes"), idx + 1 < args.count {
    let outDir = args[idx + 1]
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        WebMotionRenderer.renderKeyframes(to: outDir)
    }
    exit(0)
}

if let idx = args.firstIndex(of: "--render-web-demo"), idx + 1 < args.count {
    let outMP4 = args[idx + 1]
    var posterPath: String? = nil
    if let pIdx = args.firstIndex(of: "--poster"), pIdx + 1 < args.count {
        posterPath = args[pIdx + 1]
    }
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        WebMotionRenderer.render(to: outMP4, posterPath: posterPath)
    }
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
