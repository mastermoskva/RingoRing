import Foundation

struct FileMoveOperation: Codable, Equatable {
    let from: URL
    let to: URL
}

enum UndoAction {
    case restoreMoves(moves: [FileMoveOperation], createdDirectories: [URL])
    case deleteCopied([URL])
    case renameBack(from: URL, to: URL)
}

struct UndoRecord: Identifiable {
    let id: UUID = UUID()
    let title: String
    let detail: String
    let action: UndoAction
    let timestamp: Date = Date()

    func performUndo() throws {
        let fm = FileManager.default
        switch action {
        case .restoreMoves(let moves, let createdDirs):
            for op in moves.reversed() {
                if fm.fileExists(atPath: op.to.path) {
                    let parent = op.from.deletingLastPathComponent()
                    if !fm.fileExists(atPath: parent.path) {
                        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
                    }
                    try fm.moveItem(at: op.to, to: op.from)
                }
            }
            for dir in createdDirs.reversed() {
                if let contents = try? fm.contentsOfDirectory(atPath: dir.path), contents.isEmpty {
                    try? fm.removeItem(at: dir)
                }
            }
        case .deleteCopied(let urls):
            for url in urls {
                if fm.fileExists(atPath: url.path) {
                    try fm.removeItem(at: url)
                }
            }
        case .renameBack(let from, let to):
            if fm.fileExists(atPath: to.path) {
                try fm.moveItem(at: to, to: from)
            }
        }
    }
}
