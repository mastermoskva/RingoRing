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

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
