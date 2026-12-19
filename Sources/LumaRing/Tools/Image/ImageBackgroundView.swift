import AppKit
import SwiftUI

struct ImageBackgroundView: View {
    let url: URL
    var onClose: () -> Void

    enum BgTab: String, CaseIterable {
        case transparent = "Прозрачный"
        case solid = "Цвет"
        case gradient = "Градиент"
    }

    @State private var foregroundCG: CGImage? = nil
    @State private var composedCG: CGImage? = nil
    @State private var isLoading: Bool = true
    @State private var errorText: String? = nil
    @State private var tab: BgTab = .transparent
    @State private var solidColor: Color = .white
    @State private var gradStart: Color = Color(red: 0.99, green: 0.72, blue: 0.45)
    @State private var gradEnd: Color = Color(red: 0.56, green: 0.45, blue: 0.98)
    @State private var addShadow: Bool = true
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                checkerboardBackground
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                if isLoading {
                    VStack(spacing: 8) {
                        ProgressView()
                        Text("Удаляем фон локально на вашем Mac...")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                } else if let err = errorText {
                    Text(err).foregroundStyle(.red).padding()
                } else if let cg = composedCG ?? foregroundCG {
                    Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                        .resizable()
                        .scaledToFit()
                        .padding(10)
                }
            }
            .frame(height: 290)

            Picker("Background", selection: $tab) {
                ForEach(BgTab.allCases, id: \.self) { t in
                    Text(t.rawValue).tag(t)
                }
            }
            .pickerStyle(.segmented)

            if tab == .solid {
                HStack(spacing: 10) {
                    ForEach([Color.white, .black, Color(hex: "#F58E2B"), Color(hex: "#74A7FF"), Color(hex: "#A4F22E"), Color(hex: "#F472B6")], id: \.self) { c in
                        Circle()
                            .fill(c)
                            .frame(width: 24, height: 24)
                            .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                            .onTapGesture { solidColor = c }
                    }
                    ColorPicker("", selection: $solidColor).labelsHidden()
                }
            } else if tab == .gradient {
                HStack(spacing: 12) {
                    ColorPicker("Start", selection: $gradStart)
                    ColorPicker("End", selection: $gradEnd)
                }
            }

            Toggle("Мягкая тень за объектом", isOn: $addShadow)
                .toggleStyle(.switch)

            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(.green)
            }

            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button("Скопировать") { copyImage() }
                    .disabled(composedCG == nil && foregroundCG == nil)
                Button("Сохранить копию") { saveImage() }
                    .buttonStyle(.borderedProminent)
                    .disabled(composedCG == nil && foregroundCG == nil)
            }
        }
        .padding(18)
        .frame(width: 480)
        .task {
            do {
                let fg = try await ImageProcessor.removeBackground(url: url)
                foregroundCG = fg
                isLoading = false
                updateComposition()
            } catch {
                errorText = error.localizedDescription
                isLoading = false
            }
        }
        .onChange(of: tab) { _, _ in updateComposition() }
        .onChange(of: solidColor) { _, _ in updateComposition() }
        .onChange(of: gradStart) { _, _ in updateComposition() }
        .onChange(of: gradEnd) { _, _ in updateComposition() }
        .onChange(of: addShadow) { _, _ in updateComposition() }
    }

    private var checkerboardBackground: some View {
        Canvas { ctx, size in
            let step: CGFloat = 14
            for y in stride(from: 0, to: size.height, by: step) {
                for x in stride(from: 0, to: size.width, by: step) {
                    let odd = (Int(x / step) + Int(y / step)) % 2 == 0
                    ctx.fill(Path(CGRect(x: x, y: y, width: step, height: step)), with: .color(odd ? Color.gray.opacity(0.14) : Color.gray.opacity(0.05)))
                }
            }
        }
    }

    private func updateComposition() {
        guard let fg = foregroundCG else { return }
        let style: BackgroundFillStyle
        switch tab {
        case .transparent: style = .transparent
        case .solid: style = .solid(NSColor(solidColor))
        case .gradient: style = .gradient(NSColor(gradStart), NSColor(gradEnd))
        }
        let shadow: CGFloat = addShadow ? max(16, CGFloat(fg.width) * 0.025) : 0
        composedCG = ImageProcessor.composeWithBackground(foreground: fg, style: style, paddingRatio: tab == .transparent ? 0.02 : 0.08, shadowRadius: shadow)
    }

    private func copyImage() {
        guard let cg = composedCG ?? foregroundCG else { return }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([img])
        statusMessage = "Copied to clipboard"
    }

    private func saveImage() {
        guard let cg = composedCG ?? foregroundCG,
              let data = ImageProcessor.encode(cg, format: .png) else { return }
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "nobg", newExtension: "png")
        try? data.write(to: out)
        statusMessage = "Saved \(out.lastPathComponent)"
    }
}
