//
//  PathPoint.swift
//  Euclid
//
//  Created by Nick Lockwood on 03/01/2022.
//  Copyright © 2018 Nick Lockwood. All rights reserved.
//
//  Distributed under the permissive MIT license
//  Get the latest version from here:
//
//  https://github.com/nicklockwood/Euclid
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to deal
//  in the Software without restriction, including without limitation the rights
//  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//  copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in all
//  copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
//  SOFTWARE.
//

import Foundation

/// A point along a path.
///
/// A path point can represent a sharp corner or a curve. It has a `position` and optional `color`/`texcoord`.
/// The `orientation`  is computed automatically when the point is added to a path.
public struct PathPoint: Sendable {
    /// The position  of the path point.
    public var position: Vector {
        didSet { position = position._quantized() }
    }

    /// The texture coordinate of the path point (optional). If omitted, will be inferred automatically.
    public var texcoord: Vector?

    /// The color of the path point (optional).
    public var color: Color?

    /// A Boolean indicating whether the point is curved or sharp.
    public var isCurved: Bool

    /// The path orientation at this point, if known.
    public internal(set) var orientation: Rotation?
}

extension PathPoint: Hashable {
    public static func == (lhs: PathPoint, rhs: PathPoint) -> Bool {
        lhs.position == rhs.position &&
            lhs.texcoord == rhs.texcoord &&
            lhs.color == rhs.color &&
            lhs.isCurved == rhs.isCurved
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(position)
        hasher.combine(texcoord)
        hasher.combine(color)
        hasher.combine(isCurved)
    }
}

extension PathPoint: CustomDebugStringConvertible, CustomReflectable {
    public var debugDescription: String {
        let p = "\(position.x), \(position.y)\(position.z == 0 ? "" : ", \(position.z)")"
        let t = texcoord.map { ", texcoord: \($0.components)" } ?? ""
        let c = color.map { ", color: \($0.components)" } ?? ""
        return "PathPoint.\(isCurved ? "curve" : "point")(\(p)\(t)\(c))"
    }

    public var customMirror: Mirror {
        Mirror(self, children: [:], displayStyle: .struct)
    }
}

extension PathPoint: Codable {
    /// Creates a new path point by decoding from the given decoder.
    /// - Parameter decoder: The decoder to read data from.
    public init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        let x = try container.decode(Double.self)
        let y = try container.decode(Double.self)
        switch container.count {
        case 2:
            self.init(x, y)
        case 3:
            let isCurved: Bool, position: Vector
            do {
                isCurved = try container.decodeIfPresent(Bool.self) ?? false
                position = [x, y]
            } catch {
                isCurved = false
                position = try [x, y, container.decode(Double.self)]
            }
            self.init(position, isCurved: isCurved)
        case 4:
            let zOrU = try container.decode(Double.self)
            let isCurved: Bool, position: Vector, texcoord: Vector?
            do {
                isCurved = try container.decodeIfPresent(Bool.self) ?? false
                position = [x, y, zOrU]
                texcoord = nil
            } catch {
                isCurved = false
                position = [x, y]
                texcoord = try [zOrU, container.decode(Double.self)]
            }
            self.init(position, texcoord: texcoord, isCurved: isCurved)
        case 5:
            let zOrU = try container.decode(Double.self)
            let uOrV = try container.decode(Double.self)
            let isCurved: Bool, position: Vector, texcoord: Vector?
            do {
                isCurved = try container.decodeIfPresent(Bool.self) ?? false
                position = [x, y]
                texcoord = [zOrU, uOrV]
            } catch {
                isCurved = false
                position = [x, y, zOrU]
                texcoord = try [uOrV, container.decode(Double.self)]
            }
            self.init(position, texcoord: texcoord, isCurved: isCurved)
        case 6:
            let position = try Vector(x, y, container.decode(Double.self))
            let u = try container.decode(Double.self)
            let v = try container.decode(Double.self)
            let isCurved: Bool, texcoord: Vector?
            do {
                isCurved = try container.decodeIfPresent(Bool.self) ?? false
                texcoord = [u, v]
            } catch {
                isCurved = false
                texcoord = try [u, v, container.decode(Double.self)]
            }
            self.init(position, texcoord: texcoord, isCurved: isCurved)
        case 7:
            let position = try Vector(x, y, container.decode(Double.self))
            let uOrR = try container.decode(Double.self)
            let vOrG = try container.decode(Double.self)
            let wOrB = try container.decode(Double.self)
            let isCurved: Bool, texcoord: Vector?, color: Color?
            do {
                isCurved = try container.decodeIfPresent(Bool.self) ?? false
                texcoord = [uOrR, vOrG, wOrB]
                color = nil
            } catch {
                isCurved = false
                texcoord = nil
                color = try Color(red: uOrR, green: vOrG, blue: wOrB, alpha: container.decode(Double.self))
            }
            self.init(position, texcoord: texcoord, color: color, isCurved: isCurved)
        case 8, 9:
            let position = try Vector(x, y, container.decode(Double.self))
            var fields = container
            if container.count == 8, let color = try? Color(from: &fields),
               let curved = try? fields.decode(Bool.self)
            {
                self.init(position, color: color, isCurved: curved)
            } else if container.count == 9, let texcoord = try? Vector(from: &fields),
                      let color = try? Color(from: &fields)
            {
                self.init(position, texcoord: texcoord, color: color)
            } else {
                // Older encoders omitted texture Z before an opaque color.
                let texcoord = try Vector(container.decode(Double.self), container.decode(Double.self))
                let color = try Color(
                    red: container.decode(Double.self),
                    green: container.decode(Double.self),
                    blue: container.decode(Double.self)
                )
                try self.init(
                    position,
                    texcoord: texcoord,
                    color: color,
                    isCurved: container.decodeIfPresent(Bool.self) ?? false
                )
            }
        case 10:
            let position = try Vector(x, y, container.decode(Double.self))
            let texcoord = try Vector(from: &container)
            let r = try container.decode(Double.self)
            let g = try container.decode(Double.self)
            let b = try container.decode(Double.self)
            let isCurved: Bool, color: Color?
            do {
                isCurved = try container.decodeIfPresent(Bool.self) ?? false
                color = Color(red: r, green: g, blue: b)
            } catch {
                isCurved = false
                color = try Color(red: r, green: g, blue: b, alpha: container.decode(Double.self))
            }
            self.init(position, texcoord: texcoord, color: color, isCurved: isCurved)
        case 11:
            try self.init(
                [x, y, container.decode(Double.self)],
                texcoord: Vector(from: &container),
                color: Color(from: &container),
                isCurved: container.decode(Bool.self)
            )
        default:
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Cannot decode path point"
            )
        }
    }

    /// Encodes this path point into the given encoder.
    /// - Parameter encoder: The encoder to write data to.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        let skipTextureZ = color == nil && (texcoord?.z ?? 0) == 0
        let skipPositionZ = color == nil && position.z == 0 && skipTextureZ
        let skipAlpha = texcoord != nil && color?.alpha ?? 1 == 1
        try position.encode(to: &container, skipZ: skipPositionZ)
        try texcoord?.encode(to: &container, skipZ: skipTextureZ)
        try color?.encode(to: &container, skipA: skipAlpha)
        try isCurved ? container.encode(true) : ()
    }
}

public extension Vertex {
    /// Creates a vertex from a path point.
    /// - Parameter point: The path point to create the vertex from.
    init(_ point: PathPoint) {
        self.init(
            unchecked: point.position,
            nil,
            point.texcoord,
            point.color
        )
    }
}

public extension PathPoint {
    /// Creates a corner path point at the specified position.
    /// - Parameters:
    ///   - position: The location of the path point.
    ///   - texcoord: An optional texture coordinate for this path point.
    ///   - color: An optional vertex color for this path point.
    static func point(
        _ position: Vector,
        texcoord: Vector? = nil,
        color: Color? = nil
    ) -> PathPoint {
        .init(position, texcoord: texcoord, color: color)
    }

    /// Creates a corner path point at the specified X, Y and Z coordinates.
    /// - Parameters:
    ///   - x: The X coordinate of the path point.
    ///   - y: The Y coordinate of the path point.
    ///   - z: The Z coordinate of the path point (optional - defaults to zero).
    ///   - texcoord: An optional texture coordinate for this path point.
    ///   - color: An optional vertex color for this path point.
    static func point(
        _ x: Double,
        _ y: Double,
        _ z: Double = 0,
        texcoord: Vector? = nil,
        color: Color? = nil
    ) -> PathPoint {
        .init(x, y, z, texcoord: texcoord, color: color)
    }

    /// Creates a curved path point at the specified position.
    /// - Parameters:
    ///   - position: The location of the path point.
    ///   - texcoord: The texture coordinate corresponding to this path point.
    ///   - color: An optional vertex color for this path point.
    static func curve(
        _ position: Vector,
        texcoord: Vector? = nil,
        color: Color? = nil
    ) -> PathPoint {
        .init(position, texcoord: texcoord, color: color, isCurved: true)
    }

    /// Creates a curved path point at the specified X, Y and Z coordinates.
    /// - Parameters:
    ///   - x: The X coordinate of the path point.
    ///   - y: The Y coordinate of the path point.
    ///   - z: The Z coordinate of the path point.
    ///   - texcoord: An optional texture coordinate for this path point.
    ///   - color: An optional vertex color for this path point.
    static func curve(
        _ x: Double,
        _ y: Double,
        _ z: Double = 0,
        texcoord: Vector? = nil,
        color: Color? = nil
    ) -> PathPoint {
        .init(x, y, z, texcoord: texcoord, color: color, isCurved: true)
    }

    /// Creates a path point at the specified X, Y and Z coordinates.
    /// - Parameters:
    ///   - x: The X coordinate of the path point.
    ///   - y: The Y coordinate of the path point.
    ///   - z: The Z coordinate of the path point.
    ///   - texcoord: An optional texture coordinate for this path point.
    ///   - color: An optional vertex color for this path point.
    ///   - isCurved: A Boolean indicating if point should be curved or sharp.
    init(
        _ x: Double,
        _ y: Double,
        _ z: Double = 0,
        texcoord: Vector? = nil,
        color: Color? = nil,
        isCurved: Bool = false
    ) {
        self.init(
            .init(x, y, z),
            texcoord: texcoord,
            color: color,
            isCurved: isCurved
        )
    }

    /// Creates a path point.
    /// - Parameters:
    ///   - position: The location of the path point.
    ///   - texcoord: An optional texture coordinate for this path point.
    ///   - color: An optional vertex color for this path point.
    ///   - isCurved: A Boolean indicating if point should be curved or sharp.
    init(
        _ position: Vector,
        texcoord: Vector? = nil,
        color: Color? = nil,
        isCurved: Bool = false
    ) {
        self.position = position._quantized()
        self.texcoord = texcoord
        self.color = color
        self.isCurved = isCurved
    }

    /// Creates a path point from a vertex.
    /// - Parameter vertex: The vertex to create the point from.
    init(_ vertex: Vertex) {
        self.init(
            vertex.position,
            texcoord: vertex.texcoord,
            color: vertex.color
        )
    }

    /// Linearly interpolates between two path points.
    /// - Parameters:
    ///   - other: The path point to interpolate with.
    ///   - t: The normalized extent of interpolation, from 0 to 1.
    /// - Returns: A new path point at the interpolated position.
    func lerp(_ other: PathPoint, _ t: Double) -> PathPoint {
        interpolated(with: other, by: t)
    }

    /// Curve or uncurve the point.
    /// - Parameter isCurved: Whether the resultant point should be curved.
    func curved(_ isCurved: Bool = true) -> PathPoint {
        var point = self
        point.isCurved = isCurved
        return point
    }

    /// Replace/remove point color.
    /// - Parameter color: The color to apply to the point.
    func withColor(_ color: Color?) -> PathPoint {
        var point = self
        point.color = color
        return point
    }

    /// Replace a point position.
    /// - Parameter position: The position to apply to the point.
    func withPosition(_ position: Vector) -> PathPoint {
        var point = self
        point.position = position
        return point
    }
}
