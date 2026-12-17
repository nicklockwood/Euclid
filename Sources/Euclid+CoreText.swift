//
//  Euclid+CoreText.swift
//  Euclid
//
//  Created by Nick Lockwood on 10/03/2019.
//  Copyright © 2019 Nick Lockwood. All rights reserved.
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

/// The anchor for horizontal lines and the vertical position of a text block.
public struct TextAlignment: Hashable, Sendable {
    public enum Horizontal: String, CaseIterable, Sendable {
        case left, center, right
    }

    public enum Vertical: String, CaseIterable, Sendable {
        case baseline, top, center, bottom
    }

    public var horizontal: Horizontal
    public var vertical: Vertical

    public init(horizontal: Horizontal = .left, vertical: Vertical = .baseline) {
        self.horizontal = horizontal
        self.vertical = vertical
    }
}

#if canImport(CoreText)

import CoreText
import Foundation

public extension Path {
    /// Creates an array of glyph contours from a string and font you provide.
    /// - Parameters:
    ///   - text: The text to convert.
    ///   - font: The font to use for the text.
    ///   - alignment: The horizontal and vertical alignment.
    ///   - along: The optional path to use as the text baseline.
    ///   - offset: The text offset. Along a path, X is the distance along the baseline and Y is the height above it.
    ///   - rotation: An additional rotation to apply to each glyph around its origin.
    ///   - width: The optional width at which to line-wrap the text.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - color: An optional color to apply to the text.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: String,
        font: CTFont? = nil,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        detail: Int = 2,
        color: Color? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> [Path] {
        let attributedString = NSAttributedString(string: text, font: font, color: color)
        return self.text(
            attributedString,
            alignment: alignment,
            along: along,
            offset: offset,
            rotation: rotation,
            width: width,
            detail: detail,
            isCancelled: isCancelled
        )
    }

    /// Creates an array of glyph contours from an attributed string.
    /// Glyphs on a path follow the baseline at the midpoint of their advance.
    /// Open paths clip glyphs by that midpoint. A single closed path wraps for one circuit.
    /// - Parameters:
    ///   - text: The text to convert.
    ///   - alignment: The horizontal and vertical alignment.
    ///   - along: The optional path to use as the text baseline.
    ///   - offset: The text offset. Along a path, X is the distance along the baseline and Y is the height above it.
    ///   - rotation: An additional rotation to apply to each glyph around its origin.
    ///   - width: The optional width at which to line-wrap the text.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: NSAttributedString,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        detail: Int = 2,
        isCancelled: CancellationHandler = { false }
    ) -> [Path] {
        text.glyphs(
            along: along,
            offset: offset,
            rotation: rotation,
            width: width,
            alignment: alignment,
            isCancelled: isCancelled
        ).map {
            var (outline, transform, color) = $0
            if transform.rotation.isIdentity, transform.translation.z == 0 {
                // Apply XY translations before flattening curves to preserve flat text coordinates.
                let translated = CGMutablePath()
                translated.addPath(outline, transform: CGAffineTransform(
                    translationX: transform.translation.x, y: transform.translation.y
                ))
                outline = translated
                transform = .identity
            }
            let path = Path(outline, windingRule: .nonZero, detail: detail, color: color)
            let oriented = path.faceNormal.dot(.unitZ) > 0 ? path.inverted() : path
            return oriented.transformed(by: transform)
        }
    }
}

public extension RangeReplaceableCollection<Path> {
    /// Creates a collection of glyph contours from a string and font you provide.
    /// - Parameters:
    ///   - text: The text to convert.
    ///   - font: The font to use for the text.
    ///   - alignment: The horizontal and vertical alignment.
    ///   - along: The optional path to use as the text baseline.
    ///   - offset: The text offset. Along a path, X is the distance along the baseline and Y is the height above it.
    ///   - rotation: An additional rotation to apply to each glyph around its origin.
    ///   - width: The optional width at which to line-wrap the text.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: String,
        font: CTFont? = nil,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        detail: Int = 2,
        isCancelled: Euclid.CancellationHandler = { false }
    ) -> Self {
        Self(Path.text(
            text,
            font: font,
            alignment: alignment,
            along: along,
            offset: offset,
            rotation: rotation,
            width: width,
            detail: detail,
            isCancelled: isCancelled
        ))
    }

    /// Creates a collection of glyph contours from an attributed string.
    /// - Parameters:
    ///   - text: The text to convert.
    ///   - alignment: The horizontal and vertical alignment.
    ///   - along: The optional path to use as the text baseline.
    ///   - offset: The text offset. Along a path, X is the distance along the baseline and Y is the height above it.
    ///   - rotation: An additional rotation to apply to each glyph around its origin.
    ///   - width: The optional width at which to line-wrap the text.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: NSAttributedString,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        detail: Int = 2,
        isCancelled: Euclid.CancellationHandler = { false }
    ) -> Self {
        Self(Path.text(
            text,
            alignment: alignment,
            along: along,
            offset: offset,
            rotation: rotation,
            width: width,
            detail: detail,
            isCancelled: isCancelled
        ))
    }
}

public extension Collection<Path> where Self == [Path] {
    /// Creates an array of glyph contours from a string and font you provide.
    /// - Parameters:
    ///   - text: The text to convert.
    ///   - font: The font to use for the text.
    ///   - alignment: The horizontal and vertical alignment.
    ///   - along: The optional path to use as the text baseline.
    ///   - offset: The text offset. Along a path, X is the distance along the baseline and Y is the height above it.
    ///   - rotation: An additional rotation to apply to each glyph around its origin.
    ///   - width: The optional width at which to line-wrap the text.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: String,
        font: CTFont? = nil,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        detail: Int = 2,
        isCancelled: Euclid.CancellationHandler = { false }
    ) -> Self {
        Path.text(
            text,
            font: font,
            alignment: alignment,
            along: along,
            offset: offset,
            rotation: rotation,
            width: width,
            detail: detail,
            isCancelled: isCancelled
        )
    }

    /// Creates an array of glyph contours from an attributed string.
    /// - Parameters:
    ///   - text: The text to convert.
    ///   - alignment: The horizontal and vertical alignment.
    ///   - along: The optional path to use as the text baseline.
    ///   - offset: The text offset. Along a path, X is the distance along the baseline and Y is the height above it.
    ///   - rotation: An additional rotation to apply to each glyph around its origin.
    ///   - width: The optional width at which to line-wrap the text.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: NSAttributedString,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        detail: Int = 2,
        isCancelled: Euclid.CancellationHandler = { false }
    ) -> Self {
        Path.text(
            text,
            alignment: alignment,
            along: along,
            offset: offset,
            rotation: rotation,
            width: width,
            detail: detail,
            isCancelled: isCancelled
        )
    }
}

public extension Mesh {
    /// Creates an extruded text model from a string.
    /// - Parameters:
    ///   - text: The text to convert into a model
    ///   - font: The font to use for the text glyphs.
    ///   - alignment: The horizontal and vertical alignment.
    ///   - along: The optional path to use as the text baseline.
    ///   - offset: The text offset. Along a path, X is the distance along the baseline and Y is the height above it.
    ///   - rotation: An additional rotation to apply to each glyph around its origin.
    ///   - width: The optional width at which to line-wrap the text.
    ///   - depth: The depth of the extruded text.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - material: An optional material to apply to the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: String,
        font: CTFont? = nil,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        depth: Double = 1,
        detail: Int = 2,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        .text(
            NSAttributedString(string: text, font: font),
            alignment: alignment,
            along: along,
            offset: offset,
            rotation: rotation,
            width: width,
            depth: depth,
            detail: detail,
            material: material,
            isCancelled: isCancelled
        )
    }

    /// Creates an extruded text model from an attributed string
    /// - Parameters:
    ///   - text: The text to convert into a model
    ///   - alignment: The horizontal and vertical alignment.
    ///   - along: The optional path to use as the text baseline.
    ///   - offset: The text offset. Along a path, X is the distance along the baseline and Y is the height above it.
    ///   - rotation: An additional rotation to apply to each glyph around its origin.
    ///   - width: The optional width at which to line-wrap the text.
    ///   - depth: The depth of the extruded text.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - material: Optional material to apply to the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: NSAttributedString,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        depth: Double = 1,
        detail: Int = 2,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        var meshes = [Mesh]()
        var cache = [CGPath: [Color?: Mesh]]()
        for (outline, transform, color) in text.glyphs(
            along: along,
            offset: offset,
            rotation: rotation,
            width: width,
            alignment: alignment,
            isCancelled: isCancelled
        ) {
            guard !isCancelled() else { return .empty }
            guard let mesh = cache[outline]?[color] else {
                let path = Path(outline, windingRule: .nonZero, detail: detail, color: color)
                let mesh = Mesh.extrude(
                    path,
                    depth: depth,
                    material: material,
                    isCancelled: isCancelled
                )
                cache[outline, default: [:]][color] = mesh
                meshes.append(mesh.transformed(by: transform))
                continue
            }
            meshes.append(mesh.transformed(by: transform))
        }
        return .union(meshes, isCancelled: isCancelled)
    }
}

#if os(watchOS)
/// Workaround for missing constants on watchOS
extension NSAttributedString.Key {
    static let font = NSAttributedString.Key(rawValue: "NSFont")
}
#endif

/// Arc-length lookup for a text baseline. Gaps between subpaths add no length.
private struct TextGuide {
    private struct Segment {
        let start: Vector
        let direction: Vector
        let endDistance: Double
    }

    private let segments: [Segment]
    let length: Double
    private let wraps: Bool
    private let normal: Vector

    init?(_ path: Path) {
        var length = 0.0
        self.segments = path.orderedEdges.map { edge in
            let (distance, direction) = edge.lengthAndDirection
            length += distance
            return Segment(start: edge.start, direction: direction, endDistance: length)
        }
        guard length.isFinite, length > 0 else { return nil }
        self.length = length
        self.wraps = path.isClosed && path.subpaths.count == 1
        let normal = path.plane?.normal ?? .unitZ
        self.normal = normal.dot(normal.mostParallelAxis) < 0 ? -normal : normal
    }

    func transform(at position: Vector, advance: Double, offset: Vector, rotation: Rotation) -> Transform? {
        let halfAdvance = advance / 2
        let midpoint = position.x + halfAdvance
        var distance = offset.x + midpoint
        guard distance.isFinite else { return nil }
        if wraps {
            guard midpoint >= 0, midpoint < length else { return nil }
            distance = distance.truncatingRemainder(dividingBy: length)
            if distance < 0 { distance += length }
        } else if distance < 0 || distance > length {
            return nil
        }

        var low = 0, high = segments.count - 1
        while low < high {
            let mid = low + (high - low) / 2
            if segments[mid].endDistance <= distance {
                low = mid + 1
            } else {
                high = mid
            }
        }
        let segment = segments[low]
        let tangent = segment.direction
        let startDistance = low == 0 ? 0 : segments[low - 1].endDistance
        let up = normal.cross(tangent).direction ?? (Vector.unitY - tangent * tangent.y).normalized()
        let forward = tangent.cross(up)
        let frame = Rotation(forward: forward, up: up) ?? .identity
        let origin = segment.start + tangent * (distance - startDistance - halfAdvance)
        return Transform(
            rotation: frame * rotation,
            translation: origin + up * (position.y + offset.y) + forward * offset.z
        )
    }
}

private extension NSAttributedString {
    /// Creates a new attributed string using text in the font you provide.
    convenience init(string: String, font: CTFont?, color: Color? = nil) {
        let font = font ?? CTFontCreateWithName("Helvetica" as CFString, 1, nil)
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        attributes[.foregroundColor] = color.map(OSColor.init)
        self.init(string: string, attributes: attributes)
    }

    /// Returns the outlines, placements, and colors of the shaped glyphs.
    func glyphs(
        along path: Path?,
        offset: Vector,
        rotation: Angle,
        width: Double?,
        alignment: TextAlignment,
        isCancelled: Euclid.CancellationHandler
    ) -> [(outline: CGPath, transform: Transform, color: Color?)] {
        guard offset.isFinite, rotation.isFinite, !isCancelled() else { return [] }
        let guide = path.flatMap(TextGuide.init)
        if path != nil, guide == nil { return [] }
        let rotation = Rotation.roll(rotation)
        let framesetter = CTFramesetterCreateWithAttributedString(self as CFAttributedString)

        let range = CFRangeMake(0, 0)
        let maxSize = CGSize(width: width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        let size = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, range, nil, maxSize, nil)
        let rectPath = CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, range, rectPath, nil)
        let lines = CTFrameGetLines(frame) as! [CTLine]

        var origins = Array(repeating: CGPoint.zero, count: lines.count)
        CTFrameGetLineOrigins(frame, range, &origins)

        let baseline = origins.first?.y ?? 0
        var verticalOffset = 0.0
        if alignment.vertical != .baseline {
            var bounds = CGRect.null
            for (line, origin) in zip(lines, origins) {
                guard !isCancelled() else { return [] }
                let outline = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
                if !outline.isEmpty {
                    bounds = bounds.union(outline.offsetBy(dx: 0, dy: origin.y - baseline))
                }
            }
            if !bounds.isNull {
                verticalOffset = switch alignment.vertical {
                case .baseline: 0
                case .top: -bounds.maxY
                case .center: -bounds.midY
                case .bottom: -bounds.minY
                }
            }
        }

        var paths = [(CGPath, Transform, Color?)]()
        for (line, origin) in zip(lines, origins) {
            guard !isCancelled() else { return [] }
            let horizontalOffset: Double
            if alignment.horizontal == .left {
                horizontalOffset = origin.x
            } else {
                let advance = CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
                let space = (guide?.length ?? 0) - advance
                horizontalOffset = alignment.horizontal == .center ? space / 2 : space
            }
            let runs = CTLineGetGlyphRuns(line) as! [CTRun]
            for run in runs {
                guard !isCancelled() else { return [] }
                let attributes = CTRunGetAttributes(run) as! [NSAttributedString.Key: Any]
                let font = attributes[.font] as! CTFont
                let color = attributes[.foregroundColor] as? OSColor

                var glyph = CGGlyph()
                for index in 0 ..< CTRunGetGlyphCount(run) {
                    if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                        return []
                    }
                    let range = CFRangeMake(index, 1)
                    CTRunGetGlyphs(run, range, &glyph)
                    guard let letter = CTFontCreatePathForGlyph(font, glyph, nil) else {
                        continue
                    }

                    var position = CGPoint.zero
                    CTRunGetPositions(run, range, &position)
                    position.x += horizontalOffset
                    position.y += origin.y - baseline + verticalOffset
                    let transform: Transform
                    if let guide {
                        var advance = CGSize.zero
                        CTRunGetAdvances(run, range, &advance)
                        guard let placement = guide.transform(
                            at: Vector(position), advance: advance.width, offset: offset, rotation: rotation
                        ) else { continue }
                        transform = placement
                    } else {
                        transform = Transform(rotation: rotation, translation: Vector(position) + offset)
                    }
                    paths.append((letter, transform, color.map(Color.init)))
                }
            }
        }
        return paths
    }
}

#endif
