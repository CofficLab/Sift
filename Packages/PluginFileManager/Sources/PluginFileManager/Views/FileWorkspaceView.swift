import AppKit
import SwiftUI

/// 主内容区：Finder 风格的文件列表（导航工具栏 + 名称/大小/日期三列）。
public struct FileWorkspaceView: View {
    @ObservedObject private var model: FileWorkbenchModel

    @State private var renameTarget: FileEntry?
    @State private var renameText = ""
    @State private var isCreatingFolder = false
    @State private var newFolderName = ""

    public init(model: FileWorkbenchModel) {
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            columnHeader
            Divider()
            content
            Divider()
            statusBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
        .accessibilityIdentifier("sift.file.workspace")
        .task { await model.reload() }
        .sheet(item: $renameTarget) { entry in
            promptSheet(
                title: "重命名",
                placeholder: "新名称",
                text: $renameText,
                confirmTitle: "重命名",
                identifier: "sift.file.rename.sheet"
            ) {
                model.rename(entry, to: renameText)
                renameTarget = nil
            }
        }
        .sheet(isPresented: $isCreatingFolder) {
            promptSheet(
                title: "新建文件夹",
                placeholder: "文件夹名称",
                text: $newFolderName,
                confirmTitle: "创建",
                identifier: "sift.file.newfolder.sheet"
            ) {
                model.createFolder(named: newFolderName)
                newFolderName = ""
                isCreatingFolder = false
            }
        }
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 8) {
            controlButton("chevron.left", help: "后退", enabled: model.canGoBack) {
                model.goBack()
            }
            .accessibilityIdentifier("sift.file.back")
            controlButton("chevron.right", help: "前进", enabled: model.canGoForward) {
                model.goForward()
            }
            .accessibilityIdentifier("sift.file.forward")
            controlButton("arrow.up", help: "上一级", enabled: model.canGoUp) {
                model.goUp()
            }
            .accessibilityIdentifier("sift.file.up")

            Text(displayPath)
                .font(.callout)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .help(model.currentDirectory.path)

            searchField

            controlButton("eye", help: model.showHidden ? "隐藏不可见文件" : "显示不可见文件",
                          enabled: true, active: model.showHidden) {
                model.showHidden.toggle()
            }
            .accessibilityIdentifier("sift.file.hidden")
            controlButton("arrow.clockwise", help: "刷新", enabled: true) {
                Task { await model.reload() }
            }
            .accessibilityIdentifier("sift.file.refresh")
            controlButton("folder.badge.plus", help: "新建文件夹", enabled: true) {
                newFolderName = ""
                isCreatingFolder = true
            }
            .accessibilityIdentifier("sift.file.newfolder")
            sortMenu
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(.bar)
    }

    private var displayPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = model.currentDirectory.path
        if path == home { return "~" }
        if path.hasPrefix(home + "/") {
            return "~" + String(path.dropFirst(home.count))
        }
        return path
    }

    private var searchField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.tertiary)
            TextField("过滤当前文件夹", text: $model.searchText)
                .textFieldStyle(.plain)
                .font(.caption)
                .frame(width: 150)
            if !model.searchText.isEmpty {
                Button {
                    model.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .accessibilityIdentifier("sift.file.search")
    }

    private var sortMenu: some View {
        Menu {
            ForEach(FileSortOrder.allCases, id: \.self) { order in
                Button {
                    model.sortOrder = order
                } label: {
                    if model.sortOrder == order {
                        Label(order.title, systemImage: "checkmark")
                    } else {
                        Text(order.title)
                    }
                }
            }
            Divider()
            Button(model.sortAscending ? "升序" : "降序") {
                model.sortAscending.toggle()
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 24)
        .help("排序方式")
        .accessibilityIdentifier("sift.file.sort")
    }

    private func controlButton(
        _ systemImage: String,
        help: String,
        enabled: Bool,
        active: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 24, height: 24)
                .foregroundStyle(active ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
        .help(help)
    }

    // MARK: - List

    private var columnHeader: some View {
        HStack(spacing: 8) {
            Text("名称")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("大小")
                .frame(width: 80, alignment: .trailing)
            Text("修改日期")
                .frame(width: 130, alignment: .trailing)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .frame(height: 26)
        .background(Color(nsColor: .underPageBackgroundColor).opacity(0.6))
    }

    @ViewBuilder
    private var content: some View {
        if let error = model.errorMessage, model.entries.isEmpty {
            errorState(error)
        } else if model.entries.isEmpty, model.isLoading {
            ProgressView("正在读取…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.visibleEntries.isEmpty {
            emptyState
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.visibleEntries) { entry in
                        FileRow(
                            entry: entry,
                            isSelected: entry.path == model.selectedPath,
                            sizeText: entry.isDirectory ? "—" : FileSystemService.formatBytes(entry.size ?? 0),
                            dateText: FileSystemService.formatDate(entry.modificationDate),
                            onSelect: {
                                model.select(entry)
                            },
                            onOpen: {
                                open(entry)
                            },
                            onRevealInFinder: {
                                NSWorkspace.shared.activateFileViewerSelecting([entry.url])
                            },
                            onCopyPath: {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(entry.path, forType: .string)
                            },
                            onRename: {
                                renameText = entry.name
                                renameTarget = entry
                            },
                            onTrash: {
                                model.trash(entry)
                            }
                        )
                        Divider().padding(.leading, 34)
                    }
                }
            }
            .accessibilityIdentifier("sift.file.list")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "folder")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(.secondary)
            Text(model.searchText.isEmpty ? "这个文件夹是空的" : "没有匹配的文件")
                .font(.title3.weight(.medium))
            Text("双击文件夹进入；右侧对话框可以让 AI 列出、搜索或整理这些文件。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ error: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(.orange)
            Text("无法读取这个文件夹")
                .font(.title3.weight(.medium))
            Text(error)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            HStack(spacing: 10) {
                Button("返回上一级") { model.goUp() }
                    .disabled(!model.canGoUp)
                Button("重试") { Task { await model.reload() } }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("sift.file.error")
    }

    private var statusBar: some View {
        HStack(spacing: 10) {
            if model.isLoading {
                ProgressView().controlSize(.small)
            }
            Text("\(model.visibleEntries.count) 项")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let selected = model.selectedEntry {
                Text("已选择：\(selected.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if let error = model.errorMessage, !model.entries.isEmpty {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 26)
        .background(.bar)
    }

    private func open(_ entry: FileEntry) {
        if entry.canNavigate {
            model.navigate(to: entry.url)
        } else {
            NSWorkspace.shared.open(entry.url)
        }
    }

    // MARK: - Prompt sheet

    private func promptSheet(
        title: String,
        placeholder: String,
        text: Binding<String>,
        confirmTitle: String,
        identifier: String,
        onConfirm: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .onSubmit(onConfirm)
            HStack {
                Spacer()
                Button("取消") { dismissSheet(identifier) }
                    .keyboardShortcut(.cancelAction)
                Button(confirmTitle, action: onConfirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 340)
        .accessibilityIdentifier(identifier)
    }

    private func dismissSheet(_ identifier: String) {
        if identifier == "sift.file.rename.sheet" {
            renameTarget = nil
        } else {
            isCreatingFolder = false
        }
    }
}

// MARK: - Row

struct FileRow: View {
    let entry: FileEntry
    let isSelected: Bool
    let sizeText: String
    let dateText: String
    let onSelect: () -> Void
    let onOpen: () -> Void
    let onRevealInFinder: () -> Void
    let onCopyPath: () -> Void
    let onRename: () -> Void
    let onTrash: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: entry.path))
                .resizable()
                .frame(width: 16, height: 16)
            Text(entry.name)
                .font(.callout)
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(entry.isHidden ? Color.secondary : Color.primary)
            if entry.isSymbolicLink {
                Image(systemName: "arrow.up.right.square")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 8)
            Text(sizeText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 72, alignment: .trailing)
            Text(dateText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 118, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .background(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
        .onTapGesture(perform: onSelect)
        .onTapGesture(count: 2, perform: onOpen)
        .contextMenu {
            Button("打开", action: onOpen)
            Button("在访达中显示", action: onRevealInFinder)
            Button("拷贝路径", action: onCopyPath)
            Divider()
            Button("重命名…", action: onRename)
            Button("移到废纸篓", action: onTrash)
        }
        .accessibilityIdentifier("sift.file.row.\(entry.name)")
    }
}
