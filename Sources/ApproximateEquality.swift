//
//  ApproximateEquality.swift
//  Euclid
//
//  Created by Nick Lockwood on 29/08/2025.
//  Copyright © 2025 Nick Lockwood. All rights reserved.
//

protocol ApproximateEquality: Equatable {
    static var absoluteTolerance: Double { get }

    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool
}

extension ApproximateEquality {
    static var absoluteTolerance: Double { epsilon }

    func isApproximatelyEqual(to other: Self) -> Bool {
        isApproximatelyEqual(to: other, absoluteTolerance: Self.absoluteTolerance)
    }
}

extension Angle: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        radians.isApproximatelyEqual(to: other.radians, absoluteTolerance: absoluteTolerance)
    }
}

extension Bounds: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        min.isApproximatelyEqual(to: other.min, absoluteTolerance: absoluteTolerance) &&
            max.isApproximatelyEqual(to: other.max, absoluteTolerance: absoluteTolerance)
    }
}

extension Color: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        red.isApproximatelyEqual(to: other.red, absoluteTolerance: absoluteTolerance) &&
            green.isApproximatelyEqual(to: other.green, absoluteTolerance: absoluteTolerance) &&
            blue.isApproximatelyEqual(to: other.blue, absoluteTolerance: absoluteTolerance) &&
            alpha.isApproximatelyEqual(to: other.alpha, absoluteTolerance: absoluteTolerance)
    }
}

extension Double: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        self == other || abs(self - other) < absoluteTolerance
    }
}

extension Line: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        origin.isApproximatelyEqual(to: other.origin, absoluteTolerance: absoluteTolerance) &&
            direction.isApproximatelyEqual(to: other.direction, absoluteTolerance: absoluteTolerance)
    }
}

extension LineSegment: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        start.isApproximatelyEqual(to: other.start, absoluteTolerance: absoluteTolerance) &&
            end.isApproximatelyEqual(to: other.end, absoluteTolerance: absoluteTolerance)
    }
}

extension Mesh: ApproximateEquality {
    static var absoluteTolerance: Double { Polygon.absoluteTolerance }

    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        polygons.isApproximatelyEqual(to: other.polygons, absoluteTolerance: absoluteTolerance)
    }
}

extension Path: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        windingRule == other.windingRule && points.count == other.points.count && zip(points, other.points).allSatisfy {
            $0.isApproximatelyEqual(to: $1, absoluteTolerance: absoluteTolerance)
        }
    }
}

extension PathPoint: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        isCurved == other.isCurved &&
            position.isApproximatelyEqual(to: other.position, absoluteTolerance: absoluteTolerance) &&
            texcoord.isApproximatelyEqual(to: other.texcoord) && color.isApproximatelyEqual(to: other.color)
    }
}

extension Plane: ApproximateEquality {
    static var absoluteTolerance: Double { planeEpsilon }

    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        w.isApproximatelyEqual(to: other.w, absoluteTolerance: absoluteTolerance) &&
            isParallel(to: other, absoluteTolerance: absoluteTolerance)
    }
}

extension Polygon: ApproximateEquality {
    static var absoluteTolerance: Double { Vertex.absoluteTolerance }

    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        vertices.isApproximatelyEqual(to: other.vertices, absoluteTolerance: absoluteTolerance)
    }
}

extension Rotation: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        w.isApproximatelyEqual(to: other.w, absoluteTolerance: absoluteTolerance) &&
            x.isApproximatelyEqual(to: other.x, absoluteTolerance: absoluteTolerance) &&
            y.isApproximatelyEqual(to: other.y, absoluteTolerance: absoluteTolerance) &&
            z.isApproximatelyEqual(to: other.z, absoluteTolerance: absoluteTolerance)
    }
}

extension Vector: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        x.isApproximatelyEqual(to: other.x, absoluteTolerance: absoluteTolerance) &&
            y.isApproximatelyEqual(to: other.y, absoluteTolerance: absoluteTolerance) &&
            z.isApproximatelyEqual(to: other.z, absoluteTolerance: absoluteTolerance)
    }
}

extension Vertex: ApproximateEquality {
    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        position.isApproximatelyEqual(to: other.position, absoluteTolerance: absoluteTolerance) &&
            normal.isApproximatelyEqual(to: other.normal, absoluteTolerance: absoluteTolerance) &&
            texcoord.isApproximatelyEqual(to: other.texcoord, absoluteTolerance: absoluteTolerance) &&
            color.isApproximatelyEqual(to: other.color, absoluteTolerance: absoluteTolerance)
    }
}

extension Array: ApproximateEquality where Element: ApproximateEquality {
    static var absoluteTolerance: Double { Element.absoluteTolerance }

    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        count == other.count && zip(self, other).allSatisfy {
            $0.isApproximatelyEqual(to: $1, absoluteTolerance: absoluteTolerance)
        }
    }
}

extension Optional: ApproximateEquality where Wrapped: ApproximateEquality {
    static var absoluteTolerance: Double { Wrapped.absoluteTolerance }

    func isApproximatelyEqual(to other: Self, absoluteTolerance: Double) -> Bool {
        switch (self, other) {
        case let (lhs?, rhs?):
            lhs.isApproximatelyEqual(to: rhs, absoluteTolerance: absoluteTolerance)
        case (nil, nil):
            true
        default:
            false
        }
    }
}
