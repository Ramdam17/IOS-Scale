/// A point in canonical space. Origin at the stimulus center, x to the right,
/// y downward (the screen convention), in canonical units.
public struct CanonicalPoint: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// An axis-aligned rectangle in canonical space.
public struct CanonicalRect: Sendable, Equatable {
    public var minX: Double
    public var minY: Double
    public var maxX: Double
    public var maxY: Double

    public init(minX: Double, minY: Double, maxX: Double, maxY: Double) {
        self.minX = minX
        self.minY = minY
        self.maxX = maxX
        self.maxY = maxY
    }

    /// A rectangle of the given size centered at the origin.
    public init(centeredWidth width: Double, height: Double) {
        self.init(minX: -width / 2, minY: -height / 2, maxX: width / 2, maxY: height / 2)
    }

    public var width: Double { maxX - minX }
    public var height: Double { maxY - minY }

    /// Whether `other` lies entirely inside this rectangle (boundaries included).
    public func contains(_ other: CanonicalRect) -> Bool {
        other.minX >= minX && other.maxX <= maxX && other.minY >= minY && other.maxY <= maxY
    }

    /// Whether the point lies inside this rectangle (boundaries included).
    public func contains(_ point: CanonicalPoint) -> Bool {
        point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }
}

/// The two circle roles of every stimulus.
public enum CircleRole: String, Sendable, CaseIterable {
    case selfCircle = "self"
    case otherCircle = "other"
}

/// A circle placed in canonical space.
public struct PlacedCircle: Sendable, Equatable {
    public var role: CircleRole
    public var center: CanonicalPoint
    public var radius: Double

    public init(role: CircleRole, center: CanonicalPoint, radius: Double) {
        self.role = role
        self.center = center
        self.radius = radius
    }

    /// The circle's bounding box.
    public var bounds: CanonicalRect {
        CanonicalRect(
            minX: center.x - radius, minY: center.y - radius,
            maxX: center.x + radius, maxY: center.y + radius)
    }
}

/// Everything a renderer needs to draw one stimulus state, in canonical space.
///
/// Renderers apply one uniform scale and draw `frame` first (if any), then
/// `circles` in array order, back to front. Fills are flat and opaque, so a
/// later circle hides an earlier one where they intersect. The drawing order
/// is a constant of each modality (instrument_version).
public struct StimulusScene: Sendable, Equatable {
    /// Circles in drawing order, back to front.
    public var circles: [PlacedCircle]
    /// The set rectangle (set_membership) or scene frame (observation).
    public var frame: CanonicalRect?

    public init(circles: [PlacedCircle], frame: CanonicalRect? = nil) {
        self.circles = circles
        self.frame = frame
    }

    /// The circle with the given role.
    public func circle(_ role: CircleRole) -> PlacedCircle? {
        circles.first { $0.role == role }
    }

    /// Bounding box of everything drawn.
    public var bounds: CanonicalRect {
        var rects = circles.map(\.bounds)
        if let frame { rects.append(frame) }
        return CanonicalRect(
            minX: rects.map(\.minX).min() ?? 0, minY: rects.map(\.minY).min() ?? 0,
            maxX: rects.map(\.maxX).max() ?? 0, maxY: rects.map(\.maxY).max() ?? 0)
    }
}
