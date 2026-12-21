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
        case left, center, right, leading, trailing

        /// Returns the position of the line origin for the measured advance and available width.
        /// Use a width of zero to anchor the text at the origin.
        public func offset(for advance: Double, availableWidth: Double = 0, rightToLeft: Bool = false) -> Double {
            let space = availableWidth - advance
            return switch self {
            case .left: 0
            case .center: space / 2
            case .right: space
            case .leading: rightToLeft ? space : 0
            case .trailing: rightToLeft ? 0 : space
            }
        }
    }

    public enum Vertical: String, CaseIterable, Sendable {
        case baseline, top, center, bottom

        /// Returns the baseline offset for the given glyph bounds relative to that baseline.
        public func offset(minY: Double, maxY: Double) -> Double {
            switch self {
            case .baseline: 0
            case .top: -maxY
            case .center: -(minY + maxY) / 2
            case .bottom: -minY
            }
        }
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

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public extension NSAttributedString.Key {
    /// A `Vector` added to the placement of the affected glyphs after text layout.
    static let euclidTextOffset = Self("EuclidTextOffset")
    /// An integer like `underlineStyle` that draws a line above the text.
    static let euclidOverlineStyle = Self("EuclidOverlineStyle")
}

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
    ///   - stretchToFit: Scale each line uniformly to the length of the guide path. Defaults to false.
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
        stretchToFit: Bool = false,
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
            stretchToFit: stretchToFit,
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
    ///   - stretchToFit: Scale each line uniformly to the length of the guide path. Defaults to false.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: NSAttributedString,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        stretchToFit: Bool = false,
        detail: Int = 2,
        isCancelled: CancellationHandler = { false }
    ) -> [Path] {
        let layout = text.layout(
            along: along,
            offset: offset,
            rotation: rotation,
            width: width,
            alignment: alignment,
            stretchToFit: stretchToFit,
            isCancelled: isCancelled
        )
        return layout.glyphs.map {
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
        } + layout.decorations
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
    ///   - stretchToFit: Scale each line uniformly to the length of the guide path. Defaults to false.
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
        stretchToFit: Bool = false,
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
            stretchToFit: stretchToFit,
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
    ///   - stretchToFit: Scale each line uniformly to the length of the guide path. Defaults to false.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: NSAttributedString,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        stretchToFit: Bool = false,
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
            stretchToFit: stretchToFit,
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
    ///   - stretchToFit: Scale each line uniformly to the length of the guide path. Defaults to false.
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
        stretchToFit: Bool = false,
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
            stretchToFit: stretchToFit,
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
    ///   - stretchToFit: Scale each line uniformly to the length of the guide path. Defaults to false.
    ///   - detail: The number line segments used to approximate glyph curves.
    ///   - isCancelled: Callback used to cancel the operation.
    static func text(
        _ text: NSAttributedString,
        alignment: TextAlignment = .init(),
        along: Path? = nil,
        offset: Vector = .zero,
        rotation: Angle = .zero,
        width: Double? = nil,
        stretchToFit: Bool = false,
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
            stretchToFit: stretchToFit,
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
    ///   - stretchToFit: Scale each line uniformly to the length of the guide path. Defaults to false.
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
        stretchToFit: Bool = false,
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
            stretchToFit: stretchToFit,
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
    ///   - stretchToFit: Scale each line uniformly to the length of the guide path. Defaults to false.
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
        stretchToFit: Bool = false,
        depth: Double = 1,
        detail: Int = 2,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        var meshes = [Mesh]()
        var cache = [CGPath: [Color?: Mesh]]()
        let layout = text.layout(
            along: along,
            offset: offset,
            rotation: rotation,
            width: width,
            alignment: alignment,
            stretchToFit: stretchToFit,
            isCancelled: isCancelled
        )
        for (outline, transform, color) in layout.glyphs {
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
        for path in layout.decorations {
            guard !isCancelled() else { return .empty }
            meshes.append(.extrude(path, depth: depth, material: material, isCancelled: isCancelled))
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
        let end: Vector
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
            return Segment(start: edge.start, end: edge.end, direction: direction, endDistance: length)
        }
        guard length.isFinite, length > 0 else { return nil }
        self.length = length
        self.wraps = path.isClosed && path.subpaths.count == 1
        let normal = path.plane?.normal ?? .unitZ
        self.normal = normal.dot(normal.mostParallelAxis) < 0 ? -normal : normal
    }

    private func segmentIndex(at distance: Double) -> Int {
        var low = 0, high = segments.count - 1
        while low < high {
            let mid = low + (high - low) / 2
            if segments[mid].endDistance <= distance {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    private func up(for tangent: Vector) -> Vector {
        normal.cross(tangent).direction ?? (Vector.unitY - tangent * tangent.y).normalized()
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

        let index = segmentIndex(at: distance)
        let segment = segments[index]
        let tangent = segment.direction
        let startDistance = index == 0 ? 0 : segments[index - 1].endDistance
        let up = up(for: tangent)
        let forward = tangent.cross(up)
        let frame = Rotation(forward: forward, up: up) ?? .identity
        let origin = segment.start + tangent * (distance - startDistance - halfAdvance)
        return Transform(
            rotation: frame * rotation,
            translation: origin + up * (position.y + offset.y) + forward * offset.z
        )
    }

    /// Sweep the two edges of a decoration along the visible portion of the guide.
    /// A wrapped line can cross the seam once. Gaps between subpaths split the strip.
    func decoration(
        from start: Double,
        to end: Double,
        offset: Vector,
        thickness: Double,
        color: Color?,
        isCancelled: CancellationHandler
    ) -> [Path] {
        let lower = max(0, start + (wraps ? 0 : offset.x))
        let upper = min(length, end + (wraps ? 0 : offset.x))
        guard upper > lower else { return [] }
        var distance = lower
        if wraps {
            distance = (lower + offset.x).truncatingRemainder(dividingBy: length)
            if distance < 0 { distance += length }
        }
        let fullLoop = wraps && (upper - lower).isApproximatelyEqual(to: length)
        if fullLoop { distance = 0 }
        var remaining = upper - lower
        var index = segmentIndex(at: distance)
        var top = [PathPoint](), bottom = [PathPoint]()
        var paths = [Path]()
        func append(_ point: Vector, _ up: Vector, _ forward: Vector) {
            let center = point + up * offset.y + forward * offset.z
            let half = up * (thickness / 2)
            top.append(.point(center + half, color: color))
            bottom.append(.point(center - half, color: color))
        }
        // Use the same miter when a style run starts or ends exactly at a corner.
        func appendCorner(_ a: Segment, _ b: Segment) {
            let up = up(for: a.direction)
            let nextUp = self.up(for: b.direction)
            let miter = (up + nextUp) / max(0.125, 1 + up.dot(nextUp))
            append(a.end, miter, a.direction.cross(up))
        }
        func finish() {
            if fullLoop {
                paths.append(Path(subpaths: [Path(top).closed(), Path(bottom).closed().inverted()]))
            } else {
                paths.append(Path(top + bottom.reversed()).closed())
            }
            top.removeAll()
            bottom.removeAll()
        }
        // A partial circuit can visit its starting segment twice.
        for _ in 0 ... segments.count {
            guard remaining > 0, index < segments.count else { break }
            if isCancelled() { return [] }
            let segment = segments[index]
            let up = up(for: segment.direction)
            let forward = segment.direction.cross(up)
            let available = segment.endDistance - distance
            if top.isEmpty, !fullLoop {
                let previous = segments[index == 0 ? segments.count - 1 : index - 1]
                let start = segment.end - segment.direction * available
                if previous.end == segment.start, start.isApproximatelyEqual(to: segment.start) {
                    appendCorner(previous, segment)
                } else {
                    append(start, up, forward)
                }
            }
            let next = (index + 1) % segments.count
            if !fullLoop, remaining <= available || remaining.isApproximatelyEqual(to: available) {
                if segment.end == segments[next].start, remaining.isApproximatelyEqual(to: available) {
                    appendCorner(segment, segments[next])
                } else {
                    append(segment.end - segment.direction * (available - remaining), up, forward)
                }
                finish()
                break
            }
            if segment.end != segments[next].start {
                append(segment.end, up, forward)
                finish()
            } else {
                appendCorner(segment, segments[next])
            }
            if fullLoop, next == 0 {
                finish()
                break
            }
            remaining -= available
            distance = segment.endDistance
            index += 1
            if wraps, index == segments.count {
                index = 0
                distance = 0
            }
        }
        return paths
    }
}

// Unicode bidi classes for the first strong character rule, including isolate boundaries.
private let paragraphDirectionCharacters = try! NSRegularExpression(
    pattern: #"(\p{Bidi_Class=L})|[\p{Bidi_Class=R}\p{Bidi_Class=AL}\u2066-\u2069]"#
)

private extension CTFont {
    func decorationHeights(_ attributes: [NSAttributedString.Key: Any]) -> [Double] {
        var heights = [Double]()
        if (attributes[.underlineStyle] as? Int ?? 0) != 0 {
            heights.append(CTFontGetUnderlinePosition(self))
        }
        if (attributes[.euclidOverlineStyle] as? Int ?? 0) != 0 {
            heights.append(CTFontGetAscent(self) + CTFontGetUnderlineThickness(self) / 2)
        }
        if (attributes[.strikethroughStyle] as? Int ?? 0) != 0 {
            heights.append(CTFontGetXHeight(self) / 2)
        }
        return heights
    }
}

private struct TextLayout {
    var glyphs = [(CGPath, Transform, Color?)]()
    var decorations = [Path]()
}

private extension NSAttributedString {
    /// Creates a new attributed string using text in the font you provide.
    convenience init(string: String, font: CTFont?, color: Color? = nil) {
        let font = font ?? CTFontCreateWithName("Helvetica" as CFString, 1, nil)
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        attributes[.foregroundColor] = color.map(OSColor.init)
        self.init(string: string, attributes: attributes)
    }

    /// Resolves the paragraph's base direction, skipping strong characters inside bidi isolates.
    func isRightToLeft(in paragraph: NSRange, text: NSString) -> Bool {
        if let style = attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil) {
            if let style = style as? NSParagraphStyle {
                if style.baseWritingDirection != .natural {
                    return style.baseWritingDirection == .rightToLeft
                }
            } else if CFGetTypeID(style as AnyObject) == CTParagraphStyleGetTypeID() {
                let style = style as! CTParagraphStyle
                var direction = CTWritingDirection.natural
                if CTParagraphStyleGetValueForSpecifier(
                    style, .baseWritingDirection, MemoryLayout<CTWritingDirection>.size, &direction
                ), direction != .natural {
                    return direction == .rightToLeft
                }
            }
        }

        var rightToLeft = false
        var isolateDepth = 0
        paragraphDirectionCharacters.enumerateMatches(in: text as String, range: paragraph) { match, _, stop in
            guard let match else { return }
            switch text.character(at: match.range.location) {
            case 0x2066 ... 0x2068:
                isolateDepth += 1
            case 0x2069:
                isolateDepth = max(0, isolateDepth - 1)
            default:
                if isolateDepth == 0 {
                    rightToLeft = match.range(at: 1).location == NSNotFound
                    stop.pointee = true
                }
            }
        }
        return rightToLeft
    }

    /// Returns the outlines, placements, and colors of the shaped glyphs.
    func layout(
        along path: Path?,
        offset: Vector,
        rotation: Angle,
        width: Double?,
        alignment: TextAlignment,
        stretchToFit: Bool,
        isCancelled: Euclid.CancellationHandler
    ) -> TextLayout {
        guard offset.isFinite, rotation.isFinite, !isCancelled() else { return TextLayout() }
        let guide = path.flatMap(TextGuide.init)
        if path != nil, guide == nil { return TextLayout() }
        let fitWidth = stretchToFit ? guide?.length : nil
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

        let advances = lines
            .map { CTLineGetTypographicBounds($0, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth($0) }
        let scales = advances.map { advance in
            guard let fitWidth, advance.isFinite, advance > 0 else { return 1.0 }
            let scale = fitWidth / advance
            return scale.isFinite && scale > 0 ? scale : 1
        }
        let baseline = origins.first?.y ?? 0
        if fitWidth != nil {
            var previousY = baseline
            for index in origins.indices.dropFirst() {
                if isCancelled() { return TextLayout() }
                var ascent: CGFloat = 0
                CTLineGetTypographicBounds(lines[index], &ascent, nil, nil)
                let y = origins[index].y
                let restOfStep = previousY - y - ascent
                origins[index].y = origins[index - 1].y - restOfStep * scales[index - 1] - ascent * scales[index]
                previousY = y
            }
        }
        var verticalOffset = 0.0
        if alignment.vertical != .baseline {
            var bounds = CGRect.null
            for (index, line) in lines.enumerated() {
                guard !isCancelled() else { return TextLayout() }
                let outline = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
                if !outline.isEmpty {
                    let scale = scales[index]
                    let scaled = outline.applying(CGAffineTransform(scaleX: scale, y: scale))
                    bounds = bounds.union(scaled.offsetBy(dx: 0, dy: origins[index].y - baseline))
                }
            }
            if !bounds.isNull {
                verticalOffset = alignment.vertical.offset(minY: bounds.minY, maxY: bounds.maxY)
            }
        }

        let horizontal = alignment.horizontal
        let usesWritingDirection = horizontal == .leading || horizontal == .trailing
        let text = usesWritingDirection ? string as NSString : nil
        var paragraph = NSRange(location: 0, length: 0)
        var rightToLeft = false
        var layout = TextLayout()
        for (lineIndex, line) in lines.enumerated() {
            guard !isCancelled() else { return TextLayout() }
            let origin = origins[lineIndex]
            if let text {
                let start = CTLineGetStringRange(line).location
                if start >= 0, start < text.length, !NSLocationInRange(start, paragraph) {
                    paragraph = text.paragraphRange(for: NSRange(location: start, length: 0))
                    rightToLeft = isRightToLeft(in: paragraph, text: text)
                }
            }
            let scale = scales[lineIndex]
            let horizontalOffset = if fitWidth != nil {
                0.0
            } else {
                horizontal == .left ? origin.x : horizontal.offset(
                    for: advances[lineIndex], availableWidth: guide?.length ?? 0, rightToLeft: rightToLeft
                )
            }
            var glyphScale = CGAffineTransform(scaleX: scale, y: scale)
            let runs = CTLineGetGlyphRuns(line) as! [CTRun]
            for run in runs {
                guard !isCancelled() else { return TextLayout() }
                let attributes = CTRunGetAttributes(run) as! [NSAttributedString.Key: Any]
                let font = attributes[.font] as! CTFont
                let color = (attributes[.foregroundColor] as? OSColor).map(Color.init)
                let runOffset = offset + (attributes[.euclidTextOffset] as? Vector ?? .zero)
                guard runOffset.isFinite else { continue }
                let textMatrix = CTRunGetTextMatrix(run)
                let tracking = attributes[.init(kCTTrackingAttributeName as String)] as? CGFloat ?? 0

                let decorations = font.decorationHeights(attributes)
                if !decorations.isEmpty, CTRunGetGlyphCount(run) > 0 {
                    var start = CGPoint.zero
                    CTRunGetPositions(run, CFRangeMake(0, 1), &start)
                    start = start.applying(textMatrix)
                    // Exclude wrapping whitespace at either end, including RTL runs.
                    let advance = CTRunGetTypographicBounds(run, range, nil, nil, nil)
                    let left = max(start.x, 0)
                    let right = min(start.x + advance, advances[lineIndex])
                    let x = horizontalOffset + left * scale
                    let y = origin.y - baseline + verticalOffset + start.y * scale
                    let width = (right - left) * scale
                    let thickness = CTFontGetUnderlineThickness(font) * scale
                    for height in decorations where width > epsilon && thickness > epsilon {
                        let center = runOffset + Vector(0, y + height * scale, 0)
                        guard center.isFinite, x.isFinite, width.isFinite, thickness.isFinite else { continue }
                        if let guide {
                            layout.decorations += guide.decoration(
                                from: x, to: x + width, offset: center, thickness: thickness,
                                color: color, isCancelled: isCancelled
                            )
                        } else {
                            let line = Path.rectangle(width: width, height: thickness, color: color)
                            layout.decorations.append(line.inverted().translated(by: center + [x + width / 2, 0]))
                        }
                    }
                }

                var glyph = CGGlyph()
                for index in 0 ..< CTRunGetGlyphCount(run) {
                    if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                        return TextLayout()
                    }
                    let range = CFRangeMake(index, 1)
                    CTRunGetGlyphs(run, range, &glyph)
                    let outline = if scale == 1 {
                        CTFontCreatePathForGlyph(font, glyph, nil)
                    } else {
                        CTFontCreatePathForGlyph(font, glyph, &glyphScale)
                    }
                    guard let outline else { continue }

                    var position = CGPoint.zero
                    CTRunGetPositions(run, range, &position)
                    // Convert the glyph position from run coordinates to line coordinates.
                    position = position.applying(textMatrix)
                    position.x = position.x * scale + horizontalOffset
                    position.y = position.y * scale + origin.y - baseline + verticalOffset
                    let transform: Transform
                    if let guide {
                        var advance = CGSize.zero
                        CTRunGetAdvances(run, range, &advance)
                        // Tracking moves the next glyph, but isn't part of this glyph's midpoint.
                        // Including it can clip the last glyph even on a fitted guide.
                        guard let placement = guide.transform(
                            at: Vector(position), advance: (advance.width - tracking) * scale,
                            offset: runOffset, rotation: rotation
                        ) else { continue }
                        transform = placement
                    } else {
                        transform = Transform(rotation: rotation, translation: Vector(position) + runOffset)
                    }
                    layout.glyphs.append((outline, transform, color))
                }
            }
        }
        return layout
    }
}

#endif
