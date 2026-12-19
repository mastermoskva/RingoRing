import AppKit
import SwiftUI

@MainActor
private final class UndoToastModel: ObservableObject {
    @Published var title: String = ""
    @Published var detail: String = ""
    @Published var showUndo: Bool = false
    @Published var isPresented: Bool = false
    var onUndo: (() -> Void)?
    var onDismiss: (() -> Void)?
}

@MainActor
final class UndoToastController {
    static let shared = UndoToastController()

    private var panel: FloatingVisualPanel?
    private let model = UndoToastModel()
    private var dismissTask: Task<Void, Never>?

    private init() {}

    func showUndo(_ record: UndoRecord) {
        present(title: record.title, detail: record.detail, showUndo: true) { [weak self] in
            do {
                try record.performUndo()
                self?.showMessage(title: "Отменено", detail: record.title)
            } catch {
                self?.showMessage(title: "Не удалось отменить", detail: error.localizedDescription)
            }
        }
    }

    func showMessage(title: String, detail: String = "") {
        present(title: title, detail: detail, showUndo: false, onUndo: nil)
    }

    private func present(title: String, detail: String, showUndo: Bool, onUndo: (() -> Void)?) {
        dismissTask?.cancel()
        let width: CGFloat = 354
        let height: CGFloat = 86

        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = NSRect(x: screen.maxX - width - 10, y: screen.minY + 14, width: width, height: height)

        if panel == nil {
            let p = FloatingVisualPanel(contentRect: frame, level: .floating, hasShadow: false)
            p.contentView = NSHostingView(rootView: UndoToastView(model: model))
            panel = p
        } else {
            panel?.setFrame(frame, display: true)
        }

        model.title = title
        model.detail = detail
        model.showUndo = showUndo
        model.onUndo = onUndo
        model.onDismiss = { [weak self] in self?.hide() }
        model.isPresented = false

        panel?.orderFrontRegardless()
        DispatchQueue.main.async { [weak self] in
            self?.model.isPresented = true
        }

        let duration: UInt64 = showUndo ? 9_000_000_000 : 3_200_000_000
        dismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: duration)
            if !Task.isCancelled {
                self?.hide()
            }
        }
    }

    func hide() {
        dismissTask?.cancel()
        model.isPresented = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.19) { [weak self] in
            guard let self, !self.model.isPresented else { return }
            self.panel?.orderOut(nil)
        }
    }
}

private struct UndoToastView: View {
    @ObservedObject var model: UndoToastModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: model.showUndo ? "checkmark.circle.fill" : "sparkles")
                .font(.system(size: 18))
                .foregroundStyle(Color(hex: "#A4F22E"))

            VStack(alignment: .leading, spacing: 2) {
                Text(model.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if !model.detail.isEmpty {
                    Text(model.detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
            }
            Spacer()
            if model.showUndo {
                Button("Отменить") { model.onUndo?() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(.white))
            } else {
                Button { model.onDismiss?() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: 330, height: 62)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(red: 0.11, green: 0.11, blue: 0.13).opacity(0.94))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.14), lineWidth: 1))
                .shadow(color: .black.opacity(0.32), radius: 10, y: 4)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .floatingSpringAppear(isPresented: model.isPresented, slideOffsetY: 16, collapsedScale: 0.90)
    }
}
