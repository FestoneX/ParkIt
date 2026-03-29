import SwiftUI

// MARK: - VehicleSpriteView (wrapper that adds facing rotation + car color)

struct VehicleSpriteView: View {
    let color: Color
    let facing: String

    private var rotation: Angle {
        switch facing {
        case "up": return .degrees(0)
        case "down": return .degrees(180)
        case "left": return .degrees(270)
        case "right": return .degrees(90)
        default: return .degrees(0)
        }
    }

    var body: some View {
        CarView(carColor: color)
            .rotationEffect(rotation)
    }
}

// MARK: - CarView (exact user spec — layered ZStack with proper wheel placement)

struct CarView: View {
    var carColor: Color

    var body: some View {
        ZStack {
            // 1. The Wheels (Pushed out to the sides)
            HStack {
                VStack {
                    Capsule().fill(Color.black).frame(width: 6, height: 14)
                    Spacer()
                    Capsule().fill(Color.black).frame(width: 6, height: 14)
                }
                Spacer()
                VStack {
                    Capsule().fill(Color.black).frame(width: 6, height: 14)
                    Spacer()
                    Capsule().fill(Color.black).frame(width: 6, height: 14)
                }
            }
            // Negative padding pushes the wheels outside the main body width
            .padding(.horizontal, -3)

            // 2. Main Car Body
            RoundedRectangle(cornerRadius: 6)
                .fill(carColor)
                .frame(width: 34, height: 56)
                // Drop shadow so it pops off the asphalt
                .shadow(color: .black.opacity(0.4), radius: 3, x: 0, y: 4)

            // 3. The Roof (Slightly darker to look raised)
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.black.opacity(0.25))
                .frame(width: 26, height: 32)

            // 4. Windshield & Rear Window
            VStack {
                Rectangle().fill(Color.black.opacity(0.7)).frame(width: 24, height: 6).cornerRadius(1)
                Spacer()
                Rectangle().fill(Color.black.opacity(0.7)).frame(width: 24, height: 4).cornerRadius(1)
            }
            .frame(height: 44)

            // 5. Headlights (Yellow) & Taillights (Red)
            VStack {
                HStack(spacing: 12) {
                    Rectangle().fill(Color.yellow.opacity(0.8)).frame(width: 6, height: 2).cornerRadius(1)
                    Rectangle().fill(Color.yellow.opacity(0.8)).frame(width: 6, height: 2).cornerRadius(1)
                }
                .padding(.top, 1)

                Spacer()

                HStack(spacing: 12) {
                    Rectangle().fill(Color.red.opacity(0.8)).frame(width: 6, height: 2).cornerRadius(1)
                    Rectangle().fill(Color.red.opacity(0.8)).frame(width: 6, height: 2).cornerRadius(1)
                }
                .padding(.bottom, 1)
            }
            .frame(width: 34, height: 56)
        }
        // The total footprint of the car
        .frame(width: 40, height: 60)
        // IMPORTANT: Keep this transition for the Tow animation!
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// MARK: - TreeSpriteView (landscaping for system processes)

struct TreeSpriteView: View {
    var body: some View {
        ZStack {
            // Planter box
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: "#2a2520"))
                .frame(width: 36, height: 50)
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(Color(hex: "#3d3530"), lineWidth: 1)
                )

            // Soil
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(hex: "#342e28"))
                .frame(width: 30, height: 42)

            // Bush layers
            Circle()
                .fill(AppColors.treeDark)
                .frame(width: 24, height: 24)
                .offset(y: 2)
            Circle()
                .fill(AppColors.treeLight)
                .frame(width: 18, height: 18)
                .offset(x: -1, y: -1)
            Circle()
                .fill(AppColors.treeMid)
                .frame(width: 12, height: 12)
                .offset(x: 2, y: -3)
        }
        .frame(width: 40, height: 60)
        .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 3)
    }
}

// MARK: - TowTruckSpriteView

struct TowTruckSpriteView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.red.opacity(0.9))
                .frame(width: 30, height: 50)
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.red.opacity(0.7))
                .frame(width: 20, height: 14)
                .offset(y: -14)
            Rectangle()
                .fill(Color.gray)
                .frame(width: 3, height: 12)
                .offset(y: 14)
            Circle()
                .fill(Color.orange)
                .frame(width: 5, height: 5)
                .offset(y: -20)
        }
        .frame(width: 40, height: 60)
    }
}
