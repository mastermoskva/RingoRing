import AppKit
import SwiftUI

struct AppUninstallerView: View {
    let appURL: URL
    var onClose: () -> Void

    @State private var plan: AppUninstallPlan? = nil
    @State private var selectedIDs: Set<UUID> = []
    @State private var isScanning = true

    var body: some View {
        VStack(spacing: 14) {
            if let plan {
                HStack(spacing: 12) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: plan.appURL.path))
                        .resizable()
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.appName).font(.system(size: 16, weight: .bold))
                        Text(plan.bundleID.isEmpty ? plan.appURL.path : plan.bundleID)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(SafeFileOutput.formattedByteCount(selectedTotalSize(plan)))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.red)
                        Text("в Корзину")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))

                List {
                    HStack {
                        Image(systemName: "app.fill").foregroundStyle(.blue)
                        VStack(alignment: .leading) {
                            Text(plan.appURL.lastPathComponent).fontWeight(.medium)
                            Text("Application bundle").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(SafeFileOutput.formattedByteCount(plan.appSizeBytes))
                            .font(.system(size: 12, design: .monospaced))
                    }

                    Section("Остатки в ~/Library (\(plan.leftovers.count))") {
                        if plan.leftovers.isEmpty {
                            Text("Остаточных кэшей, настроек и логов в ~/Library не найдено.")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            ForEach(plan.leftovers) { item in
                                HStack {
                                    Toggle("", isOn: Binding(
                                        get: { selectedIDs.contains(item.id) },
                                        set: { on in
                                            if on { selectedIDs.insert(item.id) } else { selectedIDs.remove(item.id) }
                                        }
                                    ))
                                    .labelsHidden()
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.url.lastPathComponent).font(.system(size: 12.5, weight: .medium))
                                        Text("\(item.category) · \(item.url.deletingLastPathComponent().lastPathComponent)")
                                            .font(.caption2).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(SafeFileOutput.formattedByteCount(item.sizeBytes))
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .frame(height: 250)

                Text("Всё перемещается в Корзину, поэтому работает стандартный «Вернуть».")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                HStack {
                    Button("Отмена") { onClose() }
                    Spacer()
                    Button("Переместить в Корзину", role: .destructive) {
                        do {
                            let count = try FileOperations.uninstallApp(plan, selectedLeftoverIDs: selectedIDs)
                            UndoToastController.shared.showMessage(title: "Moved \(plan.appName) to Trash", detail: "\(count) items removed (Put Back available)")
                            onClose()
                        } catch {
                            UndoToastController.shared.showMessage(title: "Uninstall failed", detail: error.localizedDescription)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }
            } else if isScanning {
                ProgressView("Scanning ~/Library for leftovers...")
                    .frame(height: 180)
            }
        }
        .padding(18)
        .frame(width: 490)
        .task {
            let scanned = FileOperations.scanAppLeftovers(appURL: appURL)
            plan = scanned
            selectedIDs = Set(scanned.leftovers.map(\.id))
            isScanning = false
        }
    }

    private func selectedTotalSize(_ plan: AppUninstallPlan) -> Int64 {
        let extra = plan.leftovers.filter { selectedIDs.contains($0.id) }.reduce(0) { $0 + $1.sizeBytes }
        return plan.appSizeBytes + extra
    }
}
