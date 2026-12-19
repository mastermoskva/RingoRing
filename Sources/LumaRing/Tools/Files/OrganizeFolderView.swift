import AppKit
import SwiftUI

struct OrganizeFolderView: View {
    @State var folderURL: URL
    var onClose: () -> Void

    @State private var plan: OrganizePlan? = nil

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Image(systemName: "folder.badge.gearshape")
                    .font(.system(size: 20))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Порядок в «\(folderURL.lastPathComponent)»")
                        .font(.system(size: 15, weight: .bold))
                    Text("Предпросмотр сортировки по типам. Кнопка «Отменить» вернёт всё обратно.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Другая папка...") {
                    let p = NSOpenPanel()
                    p.canChooseDirectories = true
                    p.canChooseFiles = false
                    if p.runModal() == .OK, let u = p.url {
                        folderURL = u
                        plan = FileOperations.planOrganizeFolder(u)
                    }
                }
            }

            if let plan, !plan.groups.isEmpty {
                List {
                    ForEach(plan.groups) { group in
                        Section {
                            ForEach(group.files.prefix(6), id: \.self) { file in
                                HStack {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: file.path))
                                        .resizable().frame(width: 16, height: 16)
                                    Text(file.lastPathComponent).font(.system(size: 12.5))
                                }
                            }
                            if group.files.count > 6 {
                                Text("...and \(group.files.count - 6) more")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        } header: {
                            Label("\(group.folderName) (\(group.files.count))", systemImage: group.sfSymbol)
                        }
                    }
                }
                .frame(height: 280)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.green)
                    Text("В этой папке уже идеальный порядок!")
                        .font(.system(size: 14, weight: .medium))
                }
                .frame(height: 220)
            }

            HStack {
                Button("Отмена") { onClose() }
                Spacer()
                Button("Рассортировать (\(plan?.totalFiles ?? 0))") {
                    guard let plan else { return }
                    do {
                        let undo = try FileOperations.executeOrganize(plan)
                        UndoToastController.shared.showUndo(undo)
                        onClose()
                    } catch {
                        UndoToastController.shared.showMessage(title: "Organize failed", detail: error.localizedDescription)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled((plan?.totalFiles ?? 0) == 0)
            }
        }
        .padding(18)
        .frame(width: 500)
        .onAppear {
            plan = FileOperations.planOrganizeFolder(folderURL)
        }
    }
}
