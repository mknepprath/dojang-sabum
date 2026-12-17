import SwiftUI

/// What each Kyosanim is doing now. Tapping one selects them for the next order.
struct KyosanimStatusView: View {
    @ObservedObject var controller: ClassController

    var body: some View {
        HStack(spacing: 6) {
            ForEach(controller.kyosanim) { kyosanim in
                Button {
                    controller.selectedStudentID = nil
                    controller.selectedTarget = .kyosanim(kyosanim.id)
                } label: {
                    card(for: kyosanim)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
    }

    private func card(for kyosanim: Kyosanim) -> some View {
        let isSelected = controller.selectedTarget == .kyosanim(kyosanim.id)
        let morale = controller.moraleSystem.morale(ofGroup: kyosanim.id)
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(kyosanim.name)
                    .font(.caption.bold())
                Spacer(minLength: 2)
                Text("\(Int((morale * 100).rounded()))%")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(morale < 0.4 ? .red : .secondary)
                    .accessibilityLabel("Group morale \(Int((morale * 100).rounded()))%")
            }
            Text(kyosanim.personality.shortTitle)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(kyosanim.action.description)
                .font(.caption2)
                .foregroundColor(actionColor(kyosanim.action))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .background(Color.white.opacity(0.1))
        .overlay(Rectangle().stroke(isSelected ? Color.orange : .clear, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }

    private func actionColor(_ action: Kyosanim.Action) -> Color {
        switch action {
        case .observing: return .secondary
        case .calling: return .primary
        case .signaling, .disciplining: return .orange
        }
    }
}
