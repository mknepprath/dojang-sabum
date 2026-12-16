import SwiftUI

/// Class phase, time and morale.
struct StatusBarView: View {
    @ObservedObject var controller: ClassController

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(controller.phase.displayName)
                    .font(.headline)
                Text("\(clock(controller.phaseTime)) of \(clock(controller.phase.targetDuration))")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(isOverTime ? .orange : .secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text("Morale \(Int((controller.classMorale * 100).rounded()))%")
                    .font(.caption.monospacedDigit())
                ProgressView(value: controller.classMorale)
                    .tint(controller.classMorale < 0.4 ? .red : .green)
                    .frame(width: 90)
            }
            Text(clock(controller.classTime))
                .font(.headline.monospacedDigit())
                .accessibilityLabel("Class time \(clock(controller.classTime))")
            Button(action: controller.togglePause) {
                Image(systemName: controller.state == .paused ? "play.fill" : "pause.fill")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(controller.state == .paused ? "Resume" : "Pause")
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
    }

    private var isOverTime: Bool { controller.phaseTime > controller.phase.targetDuration }

    private func clock(_ time: TimeInterval) -> String {
        String(format: "%d:%02d", Int(time) / 60, Int(time) % 60)
    }
}
