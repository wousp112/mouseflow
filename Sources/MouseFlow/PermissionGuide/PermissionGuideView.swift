import SwiftUI

struct PermissionGuideView: View {
    static let size = CGSize(width: 304, height: 336)

    @ObservedObject var model: PermissionGuide.Model
    let onClose: () -> Void
    let onFinishPreview: () -> Void

    @State private var isDragging = false

    /// The list is on the opposite side of where the panel sits.
    private var pointsLeft: Bool { model.side != .left }

    var body: some View {
        ZStack {
            if model.isDone {
                SuccessView().transition(.scale(scale: 0.8).combined(with: .opacity))
            } else {
                instructions.transition(.opacity)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.1)))
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: Sp.l) {
            HStack(spacing: Sp.s) {
                Text("允许 MouseFlow 控制滚轮").font(.headline)
                if model.isPreview {
                    Text("预览").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.horizontal, Sp.s).padding(.vertical, 2)
                        .background(Capsule().fill(.primary.opacity(0.08)))
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭引导")
            }

            DragCard(pointsLeft: pointsLeft, isDragging: $isDragging)

            VStack(alignment: .leading, spacing: Sp.m) {
                step(1, "把图标拖入\(pointsLeft ? "左侧" : "右侧")列表", active: true)
                step(2, "或直接打开 MouseFlow 开关", active: !isDragging)
            }
            Spacer(minLength: 0)
            HStack(spacing: Sp.s) {
                if model.isPreview {
                    Text("不会改变当前授权").foregroundStyle(.secondary)
                    Spacer()
                    Button("播放完成动画", action: onFinishPreview).buttonStyle(.link)
                } else {
                    ProgressView().controlSize(.small)
                    Text("等待授权，完成后自动关闭").foregroundStyle(.secondary)
                }
            }
            .font(.callout)
        }
        .padding(Sp.xl)
    }

    private func step(_ n: Int, _ text: String, active: Bool) -> some View {
        HStack(spacing: Sp.s) {
            Text("\(n)").font(.caption.weight(.bold)).foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(active ? Color.accentColor : .secondary))
            Text(text).foregroundStyle(active ? .primary : .secondary)
        }
        .animation(.easeOut(duration: 0.2), value: active)
    }
}

/// The app icon as a draggable file, with an arrow nudging towards the list.
private struct DragCard: View {
    let pointsLeft: Bool
    @Binding var isDragging: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Sp.l) {
            if pointsLeft { arrow }
            VStack(spacing: Sp.xs) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 80, height: 80)
                Text("MouseFlow").font(.callout.weight(.medium))
            }
            .opacity(isDragging ? 0.4 : 1)
            if !pointsLeft { arrow }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 136)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(isDragging ? 0.16 : 0.08)))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .strokeBorder(Color.accentColor.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
        .overlay(AppDragSource(url: Bundle.main.bundleURL, isDragging: $isDragging))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("MouseFlow 应用图标，可拖入辅助功能列表")
    }

    private var arrow: some View {
        PhaseAnimator([false, true]) { moved in
            Image(systemName: pointsLeft ? "arrow.left" : "arrow.right")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .opacity(moved || reduceMotion ? 1 : 0.4)
                .offset(x: moved && !reduceMotion ? (pointsLeft ? -8 : 8) : 0)
        } animation: { _ in .easeInOut(duration: 0.8) }
        .frame(width: 48)
    }
}

private struct SuccessView: View {
    @State private var shown = false

    var body: some View {
        VStack(spacing: Sp.l) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 80))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .green)
                .symbolEffect(.bounce, value: shown)
            Text("已授权").font(.title2.weight(.semibold))
            Text("MouseFlow 已开始工作").foregroundStyle(.secondary)
        }
        .onAppear { shown = true }
    }
}
