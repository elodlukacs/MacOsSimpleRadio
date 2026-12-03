import SwiftUI

struct SleepTimerView: View {
    @ObservedObject var sleepTimer: SleepTimer

    var body: some View {
        ZStack {
            if sleepTimer.isActive {
                activeRow
                    .transition(.rise)
            } else {
                presetRow
                    .transition(.rise)
            }
        }
        .animation(Motion.snappy, value: sleepTimer.isActive)
    }

    private var activeRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "moon.fill")
                .font(.system(size: 11))
                .foregroundStyle(.indigo)

            Text("Sleep in \(sleepTimer.formattedRemaining)")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .numericTextTransition(countsDown: true)
                .animation(Motion.snappy, value: sleepTimer.remainingSeconds)

            Spacer()

            Button {
                sleepTimer.cancel()
            } label: {
                Text("Cancel")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.red.opacity(0.1))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .pointingHandCursor()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    private var presetRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "moon")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Text("Sleep")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Spacer()

            HStack(spacing: 4) {
                ForEach(SleepTimer.presets, id: \.self) { minutes in
                    PresetChip(minutes: minutes) {
                        sleepTimer.start(minutes: minutes)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }
}

private struct PresetChip: View {
    let minutes: Int
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text("\(minutes)m")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(isHovering ? 0.9 : 0.7))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isHovering ? Color.indigo.opacity(0.15) : Color.primary.opacity(0.06))
                )
                .contentShape(Rectangle())
                .animation(Motion.hover, value: isHovering)
        }
        .buttonStyle(.pressable)
        .pointingHandCursor { isHovering = $0 }
    }
}
