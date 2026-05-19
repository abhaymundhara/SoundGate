import SwiftUI

struct LevelMeter: View {
    let level: Double
    let isActive: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                Capsule()
                    .fill(isActive ? meterGradient : inactiveGradient)
                    .frame(width: max(6, proxy.size.width * min(max(level, 0), 1)))
            }
        }
        .frame(height: 12)
        .accessibilityLabel("Level")
        .accessibilityValue(level.percentString)
    }

    private var meterGradient: LinearGradient {
        LinearGradient(colors: [.green, .yellow, .red], startPoint: .leading, endPoint: .trailing)
    }

    private var inactiveGradient: LinearGradient {
        LinearGradient(colors: [.gray.opacity(0.45), .gray.opacity(0.25)], startPoint: .leading, endPoint: .trailing)
    }
}
