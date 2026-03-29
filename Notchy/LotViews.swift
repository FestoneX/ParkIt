import SwiftUI

// MARK: - ParkingLotView (proportional rendering, real sprites)

struct ParkingLotView: View {
    var monitor: MemoryMonitor
    let layout: LotLayout
    @State private var hoveredFleet: String? = nil
    @State private var selectedFleet: String? = nil
    @State private var selectedCarAnchor: CGRect = .zero

    var body: some View {
        GeometryReader { geo in
            let sx = geo.size.width / layout.canvas.width
            let sy = geo.size.height / layout.canvas.height

            ZStack {
                // Full asphalt — reaches every edge
                Rectangle().fill(AppColors.asphalt)

                // Asphalt grain texture (seeded random dots)
                Canvas { context, size in
                    var rng = SeededRNG(seed: 42)
                    for _ in 0..<300 {
                        let x = CGFloat.random(in: 0...size.width, using: &rng)
                        let y = CGFloat.random(in: 0...size.height, using: &rng)
                        let r = CGFloat.random(in: 0.5...1.5, using: &rng)
                        let isLight = Bool.random(using: &rng)
                        let opacity = CGFloat.random(in: 0.02...0.06, using: &rng)
                        let color = isLight ? Color.white.opacity(opacity) : Color.black.opacity(opacity)
                        context.fill(
                            Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)),
                            with: .color(color)
                        )
                    }
                }

                // Radial vignette — darken corners
                RadialGradient(
                    gradient: Gradient(colors: [Color.clear, Color.black.opacity(0.08)]),
                    center: .center, startRadius: geo.size.width * 0.25, endRadius: geo.size.width * 0.7
                )

                // Subtle center glow
                RadialGradient(
                    gradient: Gradient(colors: [Color.white.opacity(0.02), Color.clear]),
                    center: .center, startRadius: 20, endRadius: geo.size.width * 0.4
                )

                // Border
                Rectangle().strokeBorder(AppColors.lotBorder, lineWidth: 1.5)

                // Lane lines
                laneLines(sx: sx, sy: sy)

                // Lane arrows
                laneArrows(sx: sx, sy: sy)

                // Corner planters + trees
                cornerPlanters(sx: sx, sy: sy)

                // Central island
                island(sx: sx, sy: sy)

                // Parking spot lines
                ForEach(layout.allSpots, id: \.index) { spot in
                    Rectangle()
                        .strokeBorder(AppColors.parkingLines, lineWidth: 1)
                        .frame(width: spot.w * sx, height: spot.h * sy)
                        .position(x: (spot.x + spot.w / 2) * sx, y: (spot.y + spot.h / 2) * sy)
                }

                // Entrance gate
                entrance(sx: sx, sy: sy)

                // P sign
                Text("P")
                    .font(.system(size: max(8, 14 * min(sx, sy)), weight: .black))
                    .foregroundColor(AppColors.entrancePost)
                    .position(x: 356 * sx, y: 44 * sy)

                // Empty spot markers
                ForEach(layout.allSpots, id: \.index) { spot in
                    if !monitor.placedCars.contains(where: { $0.spotIndex == spot.index }) {
                        RoundedRectangle(cornerRadius: 2)
                            .strokeBorder(Color.white.opacity(0.05), lineWidth: 0.5)
                            .frame(width: (spot.w - 6) * sx, height: (spot.h - 6) * sy)
                            .position(x: (spot.x + spot.w / 2) * sx, y: (spot.y + spot.h / 2) * sy)
                    }
                }

                // Cars and landscaping (fixed 40x60 size per CarView spec)
                ForEach(monitor.placedCars) { car in
                    let cx = car.frame.midX * sx
                    let cy = car.frame.midY * sy

                    Group {
                        if car.isSystem {
                            TreeSpriteView()
                                .scaleEffect(min(sx, sy) * 0.9)
                                .position(x: cx, y: cy)
                        } else if !car.isTowing {
                            VehicleSpriteView(color: car.color, facing: car.facing)
                                .scaleEffect(min(sx, sy) * 0.9)
                                .position(x: cx, y: cy)
                                .brightness(hoveredFleet == car.appID ? 0.25 : 0)
                                .shadow(color: hoveredFleet == car.appID ? car.color.opacity(0.5) : .clear, radius: 6)
                                .scaleEffect(hoveredFleet == car.appID ? 1.08 : 1.0)
                                .animation(.easeInOut(duration: 0.15), value: hoveredFleet)
                                .onHover { h in hoveredFleet = h ? car.appID : nil }
                                .onTapGesture {
                                    selectedCarAnchor = CGRect(x: cx - 20, y: cy - 30, width: 40, height: 60)
                                    selectedFleet = (selectedFleet == car.appID) ? nil : car.appID
                                }
                        }
                    }
                }

                // Tow truck when active
                if let towID = monitor.towingAppIDs.first,
                   monitor.placedCars.contains(where: { $0.appID == towID }) {
                    TowTruckSpriteView()
                        .frame(width: 30 * sx, height: 55 * sy)
                        .position(x: 370 * sx, y: 460 * sy)
                        .transition(.move(edge: .bottom))
                        .shadow(color: .black.opacity(0.3), radius: 3, x: 0, y: 4)
                }
            }
            .popover(
                isPresented: Binding(
                    get: { selectedFleet != nil },
                    set: { if !$0 { selectedFleet = nil } }
                ),
                attachmentAnchor: .rect(.rect(selectedCarAnchor)),
                arrowEdge: .bottom
            ) {
                if let fleetID = selectedFleet {
                    FleetPopover(appID: fleetID, monitor: monitor, cars: monitor.placedCars)
                }
            }
        }
    }

    // MARK: - Lane lines

    private func laneLines(sx: CGFloat, sy: CGFloat) -> some View {
        let lineColor = Color.white.opacity(0.10)
        let dash = StrokeStyle(lineWidth: 1, dash: [6, 5])
        return ZStack {
            Path { p in p.move(to: CGPoint(x: 90*sx, y: 104*sy)); p.addLine(to: CGPoint(x: 590*sx, y: 104*sy)) }
                .stroke(lineColor, style: dash)
            Path { p in p.move(to: CGPoint(x: 90*sx, y: 410*sy)); p.addLine(to: CGPoint(x: 590*sx, y: 410*sy)) }
                .stroke(lineColor, style: dash)
            Path { p in p.move(to: CGPoint(x: 104*sx, y: 100*sy)); p.addLine(to: CGPoint(x: 104*sx, y: 420*sy)) }
                .stroke(lineColor, style: dash)
            Path { p in p.move(to: CGPoint(x: 576*sx, y: 100*sy)); p.addLine(to: CGPoint(x: 576*sx, y: 420*sy)) }
                .stroke(lineColor, style: dash)
        }
    }

    private func laneArrows(sx: CGFloat, sy: CGFloat) -> some View {
        ForEach(Array((layout.decorations.laneArrows ?? []).enumerated()), id: \.offset) { _, arrow in
            Image(systemName: "chevron.forward")
                .font(.system(size: max(5, 8 * min(sx, sy)), weight: .bold))
                .foregroundColor(AppColors.laneArrow)
                .rotationEffect(arrowRotation(arrow.dir))
                .position(x: arrow.x * sx, y: arrow.y * sy)
        }
    }

    private func arrowRotation(_ dir: String) -> Angle {
        switch dir {
        case "right": return .degrees(0); case "down": return .degrees(90)
        case "left": return .degrees(180); case "up": return .degrees(270)
        default: return .degrees(0)
        }
    }

    private func cornerPlanters(sx: CGFloat, sy: CGFloat) -> some View {
        ForEach(Array(layout.decorations.corners.enumerated()), id: \.offset) { _, c in
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(AppColors.cornerPlanter)
                    .frame(width: c.w * sx, height: c.h * sy)
                    .position(x: (c.x + c.w/2) * sx, y: (c.y + c.h/2) * sy)
                Circle().fill(AppColors.treeDark)
                    .frame(width: (c.tree_r*2+6)*min(sx,sy))
                    .position(x: c.tree_cx*sx, y: c.tree_cy*sy)
                Circle().fill(AppColors.treeMid)
                    .frame(width: (c.tree_r*2+2)*min(sx,sy))
                    .position(x: c.tree_cx*sx, y: c.tree_cy*sy)
                Circle().fill(AppColors.treeLight)
                    .frame(width: max(3, (c.tree_r*2-4)*min(sx,sy)))
                    .position(x: c.tree_cx*sx, y: c.tree_cy*sy)
            }
        }
    }

    private func island(sx: CGFloat, sy: CGFloat) -> some View {
        let isl = layout.decorations.island
        return ZStack {
            RoundedRectangle(cornerRadius: isl.corner_radius * min(sx,sy))
                .fill(AppColors.cornerPlanter)
                .frame(width: isl.w*sx, height: isl.h*sy)
                .position(x: (isl.x+isl.w/2)*sx, y: (isl.y+isl.h/2)*sy)
            Rectangle().fill(AppColors.parkingLines)
                .frame(width: isl.median_w*sx, height: max(1, isl.median_h*sy))
                .position(x: (isl.median_x+isl.median_w/2)*sx, y: (isl.median_y+isl.median_h/2)*sy)
            ForEach(Array(isl.trees.enumerated()), id: \.offset) { _, t in
                Circle().fill(AppColors.treeMid)
                    .frame(width: t.r*2*min(sx,sy))
                    .position(x: t.cx*sx, y: t.cy*sy)
            }
        }
    }

    private func entrance(sx: CGFloat, sy: CGFloat) -> some View {
        let ent = layout.decorations.entrance
        return ZStack {
            RoundedRectangle(cornerRadius: 2)
                .fill(AppColors.entrancePost)
                .frame(width: 5*sx, height: (ent.h+6)*sy)
                .position(x: ent.x*sx, y: (ent.y+ent.h/2)*sy)
                .shadow(color: AppColors.entrancePost.opacity(0.3), radius: 3)
            RoundedRectangle(cornerRadius: 2)
                .fill(AppColors.entrancePost)
                .frame(width: 5*sx, height: (ent.h+6)*sy)
                .position(x: (ent.x+ent.w)*sx, y: (ent.y+ent.h/2)*sy)
                .shadow(color: AppColors.entrancePost.opacity(0.3), radius: 3)
        }
    }
}


// MARK: - FleetPopover

struct FleetPopover: View {
    let appID: String
    var monitor: MemoryMonitor
    let cars: [PlacedCar]

    private var fleetCars: [PlacedCar] { cars.filter { $0.appID == appID } }
    private var app: MemoryMonitor.AppMemory? { monitor.lotState.apps.first { $0.id == appID } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let icon = app?.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 32, height: 32)
                        .cornerRadius(6)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(app?.name ?? appID)
                        .font(.system(size: 14, weight: .semibold))
                    if let app = app {
                        Text("\(app.memoryBytes.memoryString) (\(app.memoryBytes.percentOf(monitor.lotState.totalRAM)))")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Text("\(fleetCars.count) car\(fleetCars.count == 1 ? "" : "s") parked")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
            }

            Divider()

            if app?.isSystem == true {
                Label("Permanent landscaping", systemImage: "leaf.fill")
                    .frame(maxWidth: .infinity).padding(8)
                    .background(AppColors.treeMid.opacity(0.3)).cornerRadius(6)
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            } else {
                Button(action: {
                    if let a = app {
                        withAnimation(.easeInOut(duration: 0.6)) {
                            monitor.tow(app: a)
                        }
                    }
                }) {
                    Label("TOW APP", systemImage: "truck.box.fill")
                        .frame(maxWidth: .infinity).padding(8)
                        .background(Color.red).foregroundColor(.white).cornerRadius(6)
                        .font(.system(size: 13, weight: .semibold))
                }
                .buttonStyle(.plain)
                Text("Frees \(fleetCars.count) spot\(fleetCars.count == 1 ? "" : "s")")
                    .font(.system(size: 10)).foregroundStyle(.tertiary)
            }
        }
        .padding(14).frame(width: 230)
    }
}

// MARK: - NotchMiniView

struct NotchMiniView: View {
    let placedCars: [PlacedCar]

    func colorForSpot(_ index: Int) -> Color {
        if let car = placedCars.first(where: { $0.spotIndex == index }) {
            return car.isSystem ? AppColors.treeLight : car.color
        }
        return Color.white.opacity(0.05)
    }

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<32, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(colorForSpot(i))
                    .frame(width: 4.5, height: 14)
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(Color.black.opacity(0.4))
        .cornerRadius(4)
    }
}

// MARK: - Memory Bar

struct MemoryBar: View {
    let state: MemoryMonitor.LotState

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 1) {
                ForEach(Array(state.apps.prefix(10).enumerated()), id: \.element.id) { rank, app in
                    let fraction = CGFloat(app.memoryBytes) / CGFloat(state.totalRAM)
                    let color = app.isSystem
                        ? AppColors.systemColor
                        : (rank < AppColors.palette.count ? AppColors.palette[rank] : AppColors.palette.last!)
                    Rectangle()
                        .fill(color)
                        .frame(width: max(2, geo.size.width * fraction))
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: 6)
        .clipShape(Capsule())
        .background(Capsule().fill(Color(white: 0.2)))
    }
}
