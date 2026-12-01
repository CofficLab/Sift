import SwiftUI

/// Rail 侧栏：Finder 风格的「位置」列表。
public struct FileSidebarView: View {
    @ObservedObject private var model: FileWorkbenchModel
    private let onNavigate: (URL) -> Void

    public init(model: FileWorkbenchModel, onNavigate: @escaping (URL) -> Void) {
        self.model = model
        self.onNavigate = onNavigate
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.locations) { location in
                        locationRow(location)
                    }
                }
                .padding(.vertical, 6)
            }
            Spacer(minLength: 0)
            currentLocationFooter
        }
        .accessibilityIdentifier("sift.file.sidebar")
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("位置")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            if model.isLoading {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var currentLocationFooter: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model.currentDirectory.path)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Text("\(model.directoryCount) 个文件夹 · \(max(model.entries.count - model.directoryCount, 0)) 个文件")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private func locationRow(_ location: FileLocation) -> some View {
        let isCurrent = model.currentDirectory.path == location.url.path
        return Button {
            onNavigate(location.url)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: location.systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 16)
                    .foregroundStyle(isCurrent ? Color.accentColor : Color.secondary)
                Text(location.title)
                    .font(.callout)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
            .background(isCurrent ? Color.accentColor.opacity(0.12) : Color.clear)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sift.file.location.\(location.title)")
    }
}
