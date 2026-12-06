import Foundation

enum GuideAxis {
    /// A horizontal line (fixed y): bounds vertical scans.
    case horizontal
    /// A vertical line (fixed x): bounds horizontal scans.
    case vertical
}

struct Guide: Identifiable {
    let id = UUID()
    let axis: GuideAxis
    /// The pixel row or column the guide sits on.
    var pixel: Int
}
