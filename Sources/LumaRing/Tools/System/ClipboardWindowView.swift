import AppKit
import SwiftUI

struct ClipboardWindowView: View {
    @ObservedObject var manager: ClipboardManager
    var onClose: () -> Void

    @State private var searchText: String = ""
    @State private var activeTab: ClipboardFilterTab = .all
    @State private var selectedID: UUID? = nil

    private var filtered: [ClipboardItem] {
        manager.filteredItems(tab: activeTab, query: searchText)
    }

    private var selectedItem: ClipboardItem? {
        filtered.first { $0.id == selectedID } ?? filtered.first
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search bar (1-to-1 Luma Ring clean minimal aesthetic)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Поиск", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    manager.isPaused.toggle()
                } label: {
                    Image(systemName: manager.isPaused ? "play.circle.fill" : "pause.circle")
                        .foregroundStyle(manager.isPaused ? .orange : .secondary)
                }
                .buttonStyle(.plain)
                .help(manager.isPaused ? "Возобновить запись истории" : "Приостановить запись истории")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06)))
            .padding(.horizontal, 14)
            .padding(.top, 14)

            // Filter tabs
            HStack(spacing: 6) {
                ForEach(ClipboardFilterTab.allCases) { tab in
                    let isSelected = activeTab == tab
                    Button {
                        activeTab = tab
                    } label: {
                        HStack(spacing: 4) {
                            if tab == .starred {
                                Image(systemName: isSelected ? "star.fill" : "star")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(isSelected ? .white : .orange)
                            }
                            Text(tab.rawValue)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(isSelected ? Color.accentColor : Color.clear))
                        .foregroundStyle(isSelected ? .white : .primary.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            // Paste Queue bar if active
            if !manager.pasteQueue.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "list.number")
                        .foregroundStyle(Color.accentColor)
                    Text("Очередь вставки: \(manager.pasteQueue.count)")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button("Вставить след.") {
                        manager.pasteNextInQueue(dismissWindow: onClose)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    Button("Очистить") { manager.pasteQueue.removeAll() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Color.accentColor.opacity(0.1))
            }

            Divider()

            // History list
            if filtered.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clipboard")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary.opacity(0.6))
                    Text(manager.isPaused ? "Запись истории приостановлена" : "Пока ничего не скопировано")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filtered) { item in
                            clipboardRow(item)
                        }
                    }
                    .padding(10)
                }
            }

            Divider()

            // Bottom shortcut bar (1-to-1: Paste ↩ · Copy ⌘C · Pin ⌘P)
            HStack(spacing: 14) {
                shortcutHint("Вставить", key: "↩") {
                    if let sel = selectedItem { manager.pasteItem(sel, dismissWindow: onClose) }
                }
                shortcutHint("Копир.", key: "⌘C") {
                    if let sel = selectedItem { manager.copyToPasteboard(sel) }
                }
                shortcutHint("Закреп.", key: "⌘P") {
                    if let sel = selectedItem { manager.toggleStar(sel) }
                }
                shortcutHint("Очередь", key: "⌘Q") {
                    if let sel = selectedItem { manager.toggleQueue(sel) }
                }
                Spacer()
                if manager.isPaused {
                    Text("Пауза").font(.caption).foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color.primary.opacity(0.025))
        }
        .frame(width: 410, height: 470)
        .background(Color(NSColor.windowBackgroundColor))
    }

    private func clipboardRow(_ item: ClipboardItem) -> some View {
        let isSel = (selectedItem?.id == item.id)
        let queueIdx = manager.pasteQueue.firstIndex(of: item.id)

        return HStack(spacing: 11) {
            itemThumbnail(item)
                .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 5) {
                    sourceAppIcon(bundleID: item.sourceAppBundleID)
                        .frame(width: 13, height: 13)
                    Text("\(item.sourceAppName) · \(item.formattedDate)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            if let qIdx = queueIdx {
                Text("#\(qIdx + 1)")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor))
            }

            Button {
                manager.toggleStar(item)
            } label: {
                Image(systemName: item.isStarred ? "star.fill" : "star")
                    .font(.system(size: 13))
                    .foregroundStyle(item.isStarred ? Color.orange : Color.secondary.opacity(0.45))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(isSel ? Color.accentColor.opacity(0.12) : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            manager.pasteItem(item, dismissWindow: onClose)
        }
        .onTapGesture {
            selectedID = item.id
        }
        .contextMenu {
            Button("Вставить") { manager.pasteItem(item, dismissWindow: onClose) }
            Button("Скопировать") { manager.copyToPasteboard(item) }
            Button(item.isStarred ? "Убрать из избранного" : "В избранное") { manager.toggleStar(item) }
            Button(queueIdx == nil ? "Добавить в очередь вставки" : "Убрать из очереди") { manager.toggleQueue(item) }
            Divider()
            Button("Удалить", role: .destructive) { manager.deleteItem(item) }
        }
    }

    @ViewBuilder
    private func itemThumbnail(_ item: ClipboardItem) -> some View {
        switch item.kind {
        case .image:
            if let img = manager.image(for: item) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                roundedGlyph("photo", bg: Color.green.opacity(0.18), fg: .green)
            }
        case .file:
            if let path = item.filePath {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .scaledToFit()
            } else {
                roundedGlyph("doc", bg: Color.orange.opacity(0.18), fg: .orange)
            }
        case .link:
            roundedGlyph("link", bg: Color.blue.opacity(0.16), fg: .blue)
        case .text:
            roundedGlyph("text.alignleft", bg: Color.primary.opacity(0.08), fg: .secondary)
        }
    }

    private func roundedGlyph(_ symbol: String, bg: Color, fg: Color) -> some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(bg)
            .overlay(Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(fg))
    }

    @ViewBuilder
    private func sourceAppIcon(bundleID: String?) -> some View {
        if let bid = bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: "app.fill").font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }

    private func shortcutHint(_ label: String, key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(label).font(.system(size: 11.5)).foregroundStyle(.secondary)
                Text(key)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.08)))
            }
        }
        .buttonStyle(.plain)
    }
}
