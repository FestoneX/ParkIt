import Foundation
import AppKit
import SwiftUI

// MARK: - LotLayout (parsed from LotLayout.json)

struct LotLayout: Codable {
    let canvas: Canvas
    let totalSpots: Int
    let sections: [Section]
    let decorations: Decorations

    enum CodingKeys: String, CodingKey {
        case canvas
        case totalSpots = "total_spots"
        case sections
        case decorations
    }

    struct Canvas: Codable { let width, height: CGFloat }

    struct Section: Codable {
        let id: String
        let orientation: String
        let carFacing: String
        let spots: [SpotDef]
    }

    struct SpotDef: Codable {
        let index: Int
        let x, y, w, h: CGFloat
    }

    struct Decorations: Codable {
        let corners: [Corner]
        let island: Island
        let entrance: Entrance
        let laneArrows: [LaneArrow]?

        enum CodingKeys: String, CodingKey {
            case corners, island, entrance
            case laneArrows = "lane_arrows_counterclockwise"
        }

        struct LaneArrow: Codable {
            let x, y: CGFloat
            let dir: String
        }

        struct Corner: Codable {
            let type: String
            let x, y, w, h: CGFloat
            let tree_cx, tree_cy, tree_r: CGFloat
        }

        struct Island: Codable {
            let x, y, w, h: CGFloat
            let corner_radius: CGFloat
            let median_x, median_y, median_w, median_h: CGFloat
            let trees: [Tree]

            struct Tree: Codable { let cx, cy, r: CGFloat }
        }

        struct Entrance: Codable { let x, y, w, h: CGFloat }
    }

    var allSpots: [SpotDef] {
        sections.flatMap(\.spots).sorted { $0.index < $1.index }
    }

    func spotInfo(at index: Int) -> (x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, facing: String) {
        for section in sections {
            if let s = section.spots.first(where: { $0.index == index }) {
                return (s.x, s.y, s.w, s.h, section.carFacing)
            }
        }
        // Fallback — should never happen with valid layout
        return (0, 0, 48, 60, "down")
    }

    static func loadFromBundle() -> LotLayout {
        // Try bundle first, then file in the source directory
        if let url = Bundle.main.url(forResource: "LotLayout", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let layout = try? JSONDecoder().decode(LotLayout.self, from: data) {
            return layout
        }

        // Fallback: look next to executable
        let execURL = URL(fileURLWithPath: CommandLine.arguments[0])
        let dir = execURL.deletingLastPathComponent()
        let candidates = [
            dir.appendingPathComponent("../Resources/LotLayout.json"),
            dir.appendingPathComponent("../../Notchy/LotLayout.json"),
        ]
        for url in candidates {
            if let data = try? Data(contentsOf: url),
               let layout = try? JSONDecoder().decode(LotLayout.self, from: data) {
                return layout
            }
        }

        fatalError("LotLayout.json not found in bundle or filesystem")
    }
}

// MARK: - PlacedCar

struct PlacedCar: Identifiable, Equatable {
    let id: String  // "\(appID)-\(spotIndex)"
    let appID: String
    let appName: String
    let color: Color
    let spotIndex: Int
    let frame: CGRect
    let facing: String
    let isSystem: Bool
    var isTowing: Bool = false

    static func == (lhs: PlacedCar, rhs: PlacedCar) -> Bool {
        lhs.id == rhs.id && lhs.appID == rhs.appID && lhs.spotIndex == rhs.spotIndex && lhs.isTowing == rhs.isTowing
    }
}

// MARK: - App Colors

struct AppColors {
    static let palette: [Color] = [
        Color(hex: "#3B7DD8"),  // blue
        Color(hex: "#2DA84F"),  // green
        Color(hex: "#E8593C"),  // coral
        Color(hex: "#9B59B6"),  // purple
        Color(hex: "#E8A930"),  // amber
        Color(hex: "#3BBFA0"),  // teal
        Color(hex: "#E86DAA"),  // pink
        Color(hex: "#5B6ABF"),  // indigo
        Color(hex: "#8B6B4A"),  // brown
        Color(hex: "#7CB342"),  // lime
    ]

    static let systemColor = Color(hex: "#3E4147")
    static let asphalt = Color(hex: "#1e2126")
    static let lotBorder = Color(hex: "#33373d")
    static let parkingLines = Color.white.opacity(0.25)
    static let cornerPlanter = Color(hex: "#1a1d21")
    static let treeDark = Color(hex: "#152015")
    static let treeMid = Color(hex: "#203520")
    static let treeLight = Color(hex: "#2d4f2d")
    static let laneArrow = Color.white.opacity(0.18)
    static let entrancePost = Color(hex: "#c9a22e")
    static let emptySpotStroke = Color.white.opacity(0.04)
}

// MARK: - Color hex init

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - Seeded RNG for deterministic noise

struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
}
