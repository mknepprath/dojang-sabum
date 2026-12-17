import SwiftUI

/// The order palette. Normally orders go to the Kyosanim; tapping a student on the floor
/// swaps in the direct address options.
struct CommandPanelView: View {
    @ObservedObject var controller: ClassController

    var body: some View {
        VStack(spacing: 10) {
            if let student = controller.selectedStudent {
                directAddress(to: student)
            } else {
                orders
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(white: 0.12).ignoresSafeArea(edges: .bottom))
        .disabled(controller.state != .running)
    }

    private var orders: some View {
        VStack(spacing: 10) {
            HStack {
                Text("To: \(targetName)")
                    .font(.subheadline.bold())
                if controller.selectedTarget != .everyone {
                    Button("All") { controller.selectedTarget = .everyone }
                        .font(.subheadline)
                }
                Spacer()
                Text(controller.feedback)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .lineLimit(1)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(controller.availableCommands) { kind in
                    PanelButton(title: kind.title, color: Color(white: 0.28)) {
                        controller.issue(kind)
                    }
                }
            }

            if let next = controller.nextPhase {
                PanelButton(title: "Next: \(next.displayName)", color: Color("BeltBlue")) {
                    controller.move(to: next)
                }
            }
        }
    }

    private func directAddress(to student: Student) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Address \(student.name) directly")
                        .font(.subheadline.bold())
                    Text(description(of: student))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Cancel") { controller.selectedStudentID = nil }
                    .font(.subheadline)
            }
            HStack(spacing: 8) {
                ForEach(DirectAddress.allCases) { address in
                    PanelButton(title: address.title, color: Color("BeltRed")) {
                        controller.address(student.id, with: address)
                    }
                }
            }
        }
    }

    private func description(of student: Student) -> String {
        [student.belt.displayName + " belt", student.archetype?.displayName]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private var targetName: String {
        guard case .kyosanim(let id) = controller.selectedTarget,
              let kyosanim = controller.kyosanim.first(where: { $0.id == id }) else {
            return "All Kyosanim"
        }
        return "Kyosanim \(kyosanim.name)"
    }
}

private struct PanelButton: View {
    let title: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.bold())
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                // A plain color would bleed into the home indicator's safe area.
                .background(color, ignoresSafeAreaEdges: [])
        }
        .buttonStyle(.plain)
    }
}
