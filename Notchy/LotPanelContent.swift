import SwiftUI

/// Root SwiftUI view inside the LotPanel
struct LotPanelContent: View {
    var monitor: MemoryMonitor
    var onClose: () -> Void

    private var spotCountColor: Color {
        let used = monitor.lotState.usedSpots
        if used > 28 { return .red }
        if used > 24 { return .orange }
        return .white.opacity(0.5)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "parkingsign.circle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(AppColors.entrancePost)
                    Text("ParkIt")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(monitor.lotState.totalUsed.memoryString) / \(monitor.lotState.totalRAM.memoryString)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    Text("\(monitor.lotState.usedSpots)/32 spots")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundColor(spotCountColor)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(white: 0.10))

            // Memory bar
            MemoryBar(state: monitor.lotState)
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background(Color(white: 0.10))

            // Lot — renders proportionally at actual size, NO scaleEffect
            ParkingLotView(monitor: monitor, layout: LotLayout.loadFromBundle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(AppColors.asphalt)
                .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
        )
    }
}
