//
//  TextTests.swift
//  EuclidTests
//
//  Created by Nick Lockwood on 12/03/2019.
//  Copyright © 2019 Nick Lockwood. All rights reserved.
//

#if canImport(CoreText)

import CoreText
@testable import Euclid
import Foundation
import XCTest

final class TextTests: XCTestCase {
    func testContinuousUnderlineAcrossColorChange() throws {
        let guide = Path([.point(0, 0), .point(5, 0), .point(5, 5)])
        let font = CTFontCreateWithName("Courier" as CFString, 1, nil)
        let text = NSMutableAttributedString(string: "HH", attributes: [.font: font, .underlineStyle: 1])
        let plain = try XCTUnwrap(Path.text(text, along: guide, stretchToFit: true).last)
        text.addAttribute(.foregroundColor, value: OSColor.red, range: NSRange(location: 1, length: 1))
        let lines = Path.text(text, along: guide, stretchToFit: true).dropFirst(2)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(Bounds(lines.map(\.bounds)), plain.bounds)
        let first = try XCTUnwrap(lines.first)
        let last = try XCTUnwrap(lines.last)
        XCTAssertEqual(Set(first.points.map(\.position)).intersection(last.points.map(\.position)).count, 2)
    }

    func testDecorationsFollowLineWrappingAndAlignment() throws {
        let font = CTFontCreateWithName("Helvetica" as CFString, 1, nil)
        let text = NSAttributedString(string: "H H H H", attributes: [.font: font, .underlineStyle: 1])
        let paths = Path.text(text, alignment: .init(horizontal: .center), width: 2)
        XCTAssertEqual(paths.count, 6)
        let lines = paths.suffix(2)
        let first = try XCTUnwrap(lines.first)
        let last = try XCTUnwrap(lines.last)
        XCTAssertTrue(first.isClosed)
        XCTAssertEqual(first.bounds.size, last.bounds.size, accuracy: epsilon)
        XCTAssertEqual(first.bounds.center.x, 0, accuracy: epsilon)
        XCTAssertLessThan(first.bounds.max.y, 0)
        XCTAssertLessThan(last.bounds.max.y, first.bounds.min.y)
        XCTAssertGreaterThan(first.bounds.size.x, Bounds(paths.prefix(2).map(\.bounds)).size.x)
    }

    func testDecoratedRunUsesFontSizeAndOffset() throws {
        let font = CTFontCreateWithName("Courier" as CFString, 1, nil)
        let text = NSMutableAttributedString(string: "HH", attributes: [.font: font])
        var scale = CGAffineTransform(scaleX: 2, y: 0.5)
        let smaller = CTFontCreateWithName("Courier" as CFString, 1, &scale)
        let offset = Vector(0.25, 0.5, 0.75)
        text.append(NSAttributedString(string: "H", attributes: [
            .font: smaller, .euclidTextOffset: offset, .strikethroughStyle: 1,
        ]))
        let paths = Path.text(text)
        XCTAssertEqual(paths.count, 4)
        let line = try XCTUnwrap(paths.last)
        XCTAssertEqual(line.bounds.min.x, line.bounds.size.x + offset.x, accuracy: epsilon)
        XCTAssertEqual(line.bounds.center.y, CTFontGetXHeight(smaller) / 2 + offset.y, accuracy: epsilon)
        XCTAssertEqual(line.bounds.center.z, offset.z, accuracy: epsilon)
        XCTAssertEqual(line.bounds.size.y, CTFontGetUnderlineThickness(smaller), accuracy: epsilon)
    }

    func testDecorationsClipToOpenGuidesAndWrapClosedGuides() throws {
        let font = CTFontCreateWithName("Courier" as CFString, 1, nil)
        let text = NSAttributedString(string: "HHHH", attributes: [.font: font, .underlineStyle: 1])
        let guide = Path.line(.zero, [10, 0])
        let clipped = try XCTUnwrap(Path.text(text, along: guide, offset: [2, 0], stretchToFit: true).last)
        XCTAssertEqual(clipped.bounds.min.x, 2, accuracy: epsilon)
        XCTAssertEqual(clipped.bounds.max.x, 10, accuracy: epsilon)
        let circle = Path.circle(radius: 5, segments: 32)
        let ring = try XCTUnwrap(Path.text(text, along: circle, offset: [2, 0], stretchToFit: true).last)
        XCTAssertEqual(ring.subpaths.count, 2)
        XCTAssertTrue(ring.isClosed)
        let mesh = Mesh.extrude(ring)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertGreaterThan(mesh.signedVolume, 0)
        let wrapped = try XCTUnwrap(Path.text(text, along: circle, offset: [-1, 0]).last)
        XCTAssertTrue(wrapped.isClosed)
        XCTAssertGreaterThan(wrapped.points.count, 5)
        XCTAssertLessThan(wrapped.bounds.size.length, 4)
    }

    func testRightToLeftTextDecorationFollowsLeadingAlignment() throws {
        let font = CTFontCreateWithName("Arial" as CFString, 1, nil)
        let text = NSAttributedString(string: "שלום", attributes: [.font: font, .underlineStyle: 1])
        let paths = Path.text(text, alignment: .init(horizontal: .leading))
        let line = try XCTUnwrap(paths.last)
        let width = CTLineGetTypographicBounds(CTLineCreateWithAttributedString(text), nil, nil, nil)
        XCTAssertEqual(line.bounds.min.x, -width, accuracy: epsilon)
        XCTAssertEqual(line.bounds.max.x, 0, accuracy: epsilon)
    }

    func testTextMeshIncludesDecorations() {
        let font = CTFontCreateWithName("Helvetica" as CFString, 1, nil)
        let plain = Mesh.text("H", font: font)
        let text = NSAttributedString(string: "H", attributes: [.font: font, .euclidOverlineStyle: 1])
        let mesh = Mesh.text(text)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertGreaterThan(mesh.bounds.max.y, plain.bounds.max.y)
        XCTAssertGreaterThan(mesh.signedVolume, plain.signedVolume)
    }

    func testDecorationsDoNotBridgeGapsInGuide() {
        let text = NSAttributedString(string: "HH", attributes: [.euclidOverlineStyle: 1])
        let guide = Path(subpaths: [.line(.zero, [1, 0]), .line([3, 0], [4, 0])])
        let paths = Path.text(text, along: guide, stretchToFit: true)
        XCTAssertEqual(paths.count, 4)
        for line in paths.suffix(2) {
            XCTAssertEqual(line.bounds.size.x, 1, accuracy: epsilon)
            XCTAssertTrue(line.isClosed)
        }
    }

    func testAttributedTextOffsetsOnlyTheStyledGlyphs() {
        let font = CTFontCreateWithName("Courier" as CFString, 1, nil)
        let attributed = NSMutableAttributedString(string: "HHH", attributes: [.font: font])
        let offset = Vector(0.25, 0.5, 0.75)
        let plain = Path.text(attributed, offset: .unitX)
        attributed.addAttribute(.euclidTextOffset, value: offset, range: NSRange(location: 1, length: 1))
        let styled = Path.text(attributed, offset: .unitX)
        guard plain.count == 3, styled.count == 3 else {
            return XCTFail("Expected one path per glyph")
        }
        XCTAssertTrue(styled[0].isApproximatelyEqual(to: plain[0]))
        XCTAssertTrue(styled[1].isApproximatelyEqual(to: plain[1].translated(by: offset)))
        XCTAssertTrue(styled[2].isApproximatelyEqual(to: plain[2]))
    }

    func testTextPlacesScaledRunsAfterTheirPrefix() throws {
        let font = CTFontCreateWithName("Courier" as CFString, 1, nil)
        var scale = CGAffineTransform(scaleX: 0.5, y: 0.75)
        let smallerFont = CTFontCreateWithName("Courier" as CFString, 1, &scale)
        let prefix = NSMutableAttributedString(string: "HHHHHH", attributes: [.font: font])
        let advance = CTLineGetTypographicBounds(CTLineCreateWithAttributedString(prefix), nil, nil, nil)
        let suffix = NSAttributedString(string: "H", attributes: [.font: smallerFont])
        let offset = Vector(0.25, 0.5, 0.75)
        prefix.append(suffix)
        prefix.addAttribute(.euclidTextOffset, value: offset, range: NSRange(location: 6, length: 1))
        for guide: Path? in [nil, .line(.zero, [20, 0])] {
            let actual = try XCTUnwrap(Path.text(prefix, along: guide).last)
            let expected = try XCTUnwrap(Path.text(suffix, along: guide, offset: offset + [advance, 0, 0]).first)
            XCTAssertTrue(actual.isApproximatelyEqual(to: expected))
        }
    }

    func testLogicalAlignmentUsesParagraphDirectionAcrossWrappedLines() {
        let text = NSAttributedString(string: "\u{2067}A\u{2069}אבג 12345\nHello")
        let paths = Path.text(text, alignment: .init(horizontal: .leading), width: 3.5)
        let rightAligned = Path.text(text, alignment: .init(horizontal: .right), width: 3.5)
        let bounds = Bounds(paths)
        XCTAssertLessThan(bounds.min.x, -1)
        XCTAssertGreaterThan(bounds.max.x, 1)
        XCTAssertTrue(paths.count == rightAligned.count && paths.count > 5)
        for (index, (actual, expected)) in zip(paths, rightAligned).enumerated() {
            if index < paths.count - 5 {
                XCTAssertTrue(actual.isApproximatelyEqual(to: expected))
            } else {
                XCTAssertGreaterThan(actual.bounds.min.x, expected.bounds.min.x)
            }
        }
    }

    func testLogicalAlignmentReadsCoreTextParagraphStyle() {
        var direction = CTWritingDirection.rightToLeft
        let style = withUnsafePointer(to: &direction) { direction in
            var setting = CTParagraphStyleSetting(
                spec: .baseWritingDirection, valueSize: MemoryLayout<CTWritingDirection>.size, value: direction
            )
            return CTParagraphStyleCreate(&setting, 1)
        }
        let text = NSAttributedString(string: "Hello", attributes: [.paragraphStyle: style])
        let leading = Path.text(text, alignment: .init(horizontal: .leading))
        let right = Path.text(text, alignment: .init(horizontal: .right))
        XCTAssertEqual(leading, right)
        XCTAssertFalse(leading.isEmpty)
    }

    func testTextOverloadsApplyGlyphRotationAlongTheGuide() {
        let string = "L"
        let font = CTFontCreateWithName("Helvetica" as CFString, 1, nil)
        let text = NSAttributedString(
            string: string, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
        )
        let start = Vector(10, 20)
        let guide = Path.line(start, start + .unitY * 10)
        // The glyph rotation cancels the quarter turn of the vertical guide.
        let expected = Path.text(text).translated(by: start)
        let stringCollection: ContiguousArray<Path> = .text(string, along: guide, rotation: .halfPi)
        let attributedCollection: ContiguousArray<Path> = .text(text, along: guide, rotation: .halfPi)
        for paths in [
            Path.text(string, along: guide, rotation: .halfPi),
            Path.text(text, along: guide, rotation: .halfPi),
            [Path].text(string, along: guide, rotation: .halfPi),
            [Path].text(text, along: guide, rotation: .halfPi),
            Array(stringCollection),
            Array(attributedCollection),
        ] {
            XCTAssertEqual(paths.count, 1)
            for (actual, expected) in zip(paths, expected) {
                XCTAssertTrue(actual.isApproximatelyEqual(to: expected))
            }
        }

        let expectedMesh = Mesh.text(text).translated(by: start)
        for mesh in [
            Mesh.text(string, along: guide, rotation: .halfPi),
            Mesh.text(text, along: guide, rotation: .halfPi),
        ] {
            XCTAssertEqual(mesh.bounds.min, expectedMesh.bounds.min, accuracy: epsilon)
            XCTAssertEqual(mesh.bounds.max, expectedMesh.bounds.max, accuracy: epsilon)
            XCTAssertEqual(mesh.signedVolume, expectedMesh.signedVolume, accuracy: epsilon)
        }
    }

    func testTextOverloadsApplyAlignment() {
        let string = "HH"
        let font = CTFontCreateWithName("Courier" as CFString, 1, nil)
        let text = NSAttributedString(string: string, attributes: [.font: font])
        let alignment = TextAlignment(horizontal: .right, vertical: .top)
        let guide = Path.line(.zero, [10, 0])
        let expected = Path.text(text, alignment: alignment, along: guide)
        let bounds = Bounds(expected)
        XCTAssertEqual(expected.count, 2)
        XCTAssertGreaterThan(bounds.min.x, 8)
        XCTAssertEqual(bounds.max.y, 0, accuracy: epsilon)

        let stringCollection: ContiguousArray<Path> = .text(string, font: font, alignment: alignment, along: guide)
        let attributedCollection: ContiguousArray<Path> = .text(text, alignment: alignment, along: guide)
        for paths in [
            Path.text(string, font: font, alignment: alignment, along: guide),
            [Path].text(string, font: font, alignment: alignment, along: guide),
            [Path].text(text, alignment: alignment, along: guide),
            Array(stringCollection),
            Array(attributedCollection),
        ] {
            XCTAssertEqual(paths, expected)
        }

        let expectedMesh = Mesh.extrude(expected)
        for mesh in [
            Mesh.text(string, font: font, alignment: alignment, along: guide),
            Mesh.text(text, alignment: alignment, along: guide),
        ] {
            XCTAssertEqual(mesh.bounds.min, expectedMesh.bounds.min, accuracy: epsilon)
            XCTAssertEqual(mesh.bounds.max, expectedMesh.bounds.max, accuracy: epsilon)
            XCTAssertEqual(mesh.signedVolume, expectedMesh.signedVolume, accuracy: epsilon)
        }

        XCTAssertEqual(Path.text(text, alignment: .init()), Path.text(text))
        XCTAssertEqual(Mesh.text(text, alignment: .init()), Mesh.text(text))
    }

    func testTextAlongVerticalBaselineUsesGlyphAdvancesAndOrientation() {
        let guide = Path.line([10, 20], [10, 120])
        let flat = Path.text("AB O")
        let guided: ContiguousArray<Path> = .text("AB O", along: guide, offset: [5, 3, 0])
        XCTAssertEqual(guided.count, flat.count)
        for (actual, glyph) in zip(guided, flat) {
            let expected = glyph.rotated(by: .roll(-.halfPi)).translated(by: [7, 25])
            XCTAssertTrue(actual.isApproximatelyEqual(to: expected))
            XCTAssertEqual(actual.windingRule, .nonZero)
        }

        let flatMesh = Mesh.text("AB O")
        let guidedMesh = Mesh.text("AB O", along: guide, offset: [5, 3, 0])
        let expectedMesh = flatMesh.rotated(by: .roll(-.halfPi)).translated(by: [7, 25])
        XCTAssertEqual(guidedMesh.bounds.min, expectedMesh.bounds.min, accuracy: epsilon)
        XCTAssertEqual(guidedMesh.bounds.max, expectedMesh.bounds.max, accuracy: epsilon)
        XCTAssertEqual(guidedMesh.signedVolume, expectedMesh.signedVolume, accuracy: epsilon)
    }

    func testTextOverloadsStretchToFitTheGuide() {
        let string = "HHHH"
        let font = CTFontCreateWithName("Courier" as CFString, 10, nil)
        let text = NSAttributedString(string: string, attributes: [.font: font])
        let guide = Path.line(.zero, [10, 0])
        let expected = Path.text(text, alignment: .init(), along: guide, stretchToFit: true)
        XCTAssertEqual(expected.count, 4)

        let stringCollection: ContiguousArray<Path> = .text(string, font: font, along: guide, stretchToFit: true)
        let attributedCollection: ContiguousArray<Path> = .text(text, along: guide, stretchToFit: true)
        for paths in [
            Path.text(string, font: font, along: guide, stretchToFit: true),
            Path.text(text, along: guide, stretchToFit: true),
            [Path].text(string, font: font, along: guide, stretchToFit: true),
            [Path].text(text, along: guide, stretchToFit: true),
            Array(stringCollection),
            Array(attributedCollection),
        ] {
            XCTAssertEqual(paths, expected)
        }

        let expectedMesh = Mesh.extrude(expected)
        for mesh in [
            Mesh.text(string, font: font, along: guide, stretchToFit: true),
            Mesh.text(text, along: guide, stretchToFit: true),
        ] {
            XCTAssertEqual(mesh.bounds.min, expectedMesh.bounds.min, accuracy: epsilon)
            XCTAssertEqual(mesh.bounds.max, expectedMesh.bounds.max, accuracy: epsilon)
            XCTAssertEqual(mesh.signedVolume, expectedMesh.signedVolume, accuracy: epsilon)
        }
    }

    func testTrackingDoesNotClipTheLastGlyphOnAFittedGuide() {
        let font = CTFontCreateWithName("Helvetica" as CFString, 1, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .init(kCTTrackingAttributeName as String): 1.0,
        ]
        for string in ["H", "HH"] {
            let text = NSAttributedString(string: string, attributes: attributes)
            let plain = Path.text(text)
            let line = CTLineCreateWithAttributedString(text)
            let width = CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
            let guide = Path.line(.zero, [width, 0])
            let fitted = Path.text(text, along: guide, stretchToFit: true)
            XCTAssertEqual(fitted.count, string.count)
            XCTAssertEqual(Bounds(fitted).min, Bounds(plain).min, accuracy: epsilon)
            XCTAssertEqual(Bounds(fitted).max, Bounds(plain).max, accuracy: epsilon)
            let closed = Path.rectangle(width: 2, height: 2)
            XCTAssertEqual(Path.text(text, along: closed, stretchToFit: true).count, string.count)
        }
    }

    func testTextAlongPathClipsOpenGuidesAndWrapsClosedGuides() {
        let font = CTFontCreateWithName("Courier" as CFString, 10, nil)
        let text = "HHHH"
        let line = Path.line(.zero, [10, 0])
        XCTAssertEqual(Path.text(text, font: font, along: line).count, 2)
        let attributed = NSAttributedString(string: text, attributes: [.font: font])
        XCTAssertEqual(Path.text(attributed, alignment: .init(), along: line, stretchToFit: true).count, 4)
        XCTAssertEqual(Path.text(text, font: font, along: line, offset: [-8, 0]).count, 2)
        XCTAssertTrue(Path.text(text, font: font, along: .empty).isEmpty)

        let loop = Path.square(size: 10)
        let first = Path.text(text, font: font, along: loop, offset: [-2, 0])
        let nextLap = Path.text(text, font: font, along: loop, offset: [loop.length - 2, 0])
        XCTAssertEqual(first.count, 4)
        XCTAssertEqual(first, nextLap)
        let longText = String(repeating: "H", count: 20)
        XCTAssertLessThan(Path.text(longText, font: font, along: loop).count, 20)
        let attributedLongText = NSAttributedString(string: longText, attributes: [.font: font])
        let fitted = Path.text(attributedLongText, alignment: .init(), along: loop, stretchToFit: true)
        XCTAssertEqual(fitted.count, 20)
    }

    func testHelloWorldCircularExtrusionPreservesCounters() {
        let rail = Path.circle(radius: 1, segments: 16)
        XCTAssertTrue(rail.isClosed)
        for path in Path.text("Hello\nWorld") where path.subpaths.count > 1 {
            let mesh = Mesh.extrude(path, along: rail)
            let submeshes = mesh.submeshes
            let expectedPolygonCount = path.subpaths.reduce(0) {
                $0 + Mesh.extrude($1, along: rail).polygons.count
            }
            XCTAssertEqual(mesh.polygons.count, expectedPolygonCount)
            XCTAssertEqual(submeshes.count, path.subpaths.count)
            XCTAssertEqual(submeshes.filter { $0.signedVolume < 0 }.count, 1)
            XCTAssertTrue(mesh.isWatertight)
        }
    }

    private let textInsetDetails = [1, 2, 4, 8]
    private let positiveTextInsetDistances = [0.005, 0.01, 0.015, 0.02, 0.022, 0.024, 0.026, 0.027, 0.0275, 0.028]
    private let collapsedTextInsetDistances = [0.032, 0.035]
    private let lowercaseAOutsetDistances = [-0.01, -0.032, -0.034, -0.0345]

    func testTextPaths() {
        let text = NSAttributedString(string: "Hello")
        let paths = Path.text(text)
        XCTAssertEqual(paths.count, 5)
        XCTAssertEqual(paths.map(\.windingRule), Array(repeating: .nonZero, count: 5))
        XCTAssertEqual(paths.map(\.subpaths.count), [
            1, 2, 1, 1, 2,
        ])
    }

    func testLowercaseTextPaths() {
        let paths = Path.text("hello")
        XCTAssertEqual(paths.count, 5)
        XCTAssertEqual(paths.map(\.subpaths.count), [
            1, 2, 1, 1, 2,
        ])
    }

    func testTextPathCollectionPreservesContextType() {
        let paths: ContiguousArray<Path> = .text("hello")
        XCTAssertEqual(paths.count, 5)
    }

    func testLowercaseTextFillDoesNotNeedDetessellation() {
        let filledMesh = Mesh.fill(.text("hello"))
        let detessellatedMesh = filledMesh.detessellate()
        XCTAssertEqual(detessellatedMesh.polygons.count, filledMesh.polygons.count)
        XCTAssertEqual(detessellatedMesh.surfaceArea, filledMesh.surfaceArea, accuracy: epsilon)
        let polygons = detessellatedMesh.polygons
        XCTAssertEqual(polygons.count, 10)
        XCTAssertEqual(polygons.flatMap { $0.triangulate() }.count, 206)
    }

    func testLowercaseEFillHasNoScanlineArtifacts() {
        let mesh = Mesh.fill(.text("e"))

        XCTAssertEqual(mesh.polygons.count, 2)
        XCTAssertEqual(mesh.polygons.flatMap { $0.triangulate() }.count, 88)
    }

    func testLowercaseEExtrusionHasNoBooleanFragments() throws {
        let path = try XCTUnwrap(Path.text("e").first)
        let mesh = Mesh.extrude(path)
        let caps = mesh.polygons.filter { abs($0.plane.normal.z) > 0.5 }

        XCTAssertEqual(caps.count, 2)
        XCTAssertEqual(caps.filter { $0.plane.normal.z > 0.5 }.count, 1)
        XCTAssertEqual(caps.filter { $0.plane.normal.z < -0.5 }.count, 1)
        XCTAssertTrue(mesh.isWatertight)
    }

    func testTextMeshWithAttributedString() {
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        let attributes = [NSAttributedString.Key.font: font]
        let string = NSAttributedString(string: "Hello", attributes: attributes)
        let mesh = Mesh.text(string, depth: 1.0)
        XCTAssertEqual(mesh.bounds.min.z, -0.5)
        XCTAssertEqual(mesh.bounds.max.z, 0.5)
        XCTAssertGreaterThan(mesh.bounds.max.x, 20)
        XCTAssertGreaterThan(mesh.polygons.count, 100)
    }

    func testTextMeshWithString() {
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        let mesh = Mesh.text("Hello", font: font, depth: 1.0)
        XCTAssertEqual(mesh.bounds.min.z, -0.5)
        XCTAssertEqual(mesh.bounds.max.z, 0.5)
        XCTAssertGreaterThan(mesh.bounds.max.x, 20)
        XCTAssertGreaterThan(mesh.polygons.count, 100)
    }

    func testTwistedExtrudedTextArrayMatchesCompoundPathBounds() {
        let paths = Path.text("Hello")
        let arrayMesh = Mesh.extrude(paths, twist: .halfPi, sections: 8)
        let compoundMesh = Mesh.extrude(Path(subpaths: paths), twist: .halfPi, sections: 8)

        XCTAssertEqual(arrayMesh.bounds.min.x, compoundMesh.bounds.min.x, accuracy: 1)
        XCTAssertEqual(arrayMesh.bounds.min.y, compoundMesh.bounds.min.y, accuracy: 1)
        XCTAssertEqual(arrayMesh.bounds.min.z, compoundMesh.bounds.min.z, accuracy: epsilon)
        XCTAssertEqual(arrayMesh.bounds.max.x, compoundMesh.bounds.max.x, accuracy: 1)
        XCTAssertEqual(arrayMesh.bounds.max.y, compoundMesh.bounds.max.y, accuracy: 1)
        XCTAssertEqual(arrayMesh.bounds.max.z, compoundMesh.bounds.max.z, accuracy: epsilon)
        XCTAssertEqual(arrayMesh.surfaceArea, compoundMesh.surfaceArea, accuracy: 10)
    }

    func testExtrudedCharacterHasCorrectWinding() {
        let mesh = Mesh.extrude(.text("e")).makeWatertight()
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertTrue(mesh.isConsistentlyWound)
    }

    func testExtrudedLowercaseQAlongCurveHasCorrectWinding() {
        let mesh = Mesh.extrude(.text("q"), along: .curve([
            .point(0, 0, 0),
            .curve(1, 0, 0),
            .point(1, 0, 1),
        ])).makeWatertight()

        XCTAssertTrue(mesh.isWatertight)
        XCTAssertTrue(mesh.isConsistentlyWound)
        XCTAssertGreaterThan(mesh.signedVolume, 0)
        XCTAssertTrue(mesh.vertexNormalsFaceOutward)
    }

    func testExtrudedTextWithHoleHasOutwardRimVertexNormals() {
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        let mesh = Mesh.extrude(.text("o", font: font))
        let sidePolygons = mesh.polygons.filter { abs($0.plane.normal.z) < 0.5 }
        let normalDots = sidePolygons.flatMap { polygon in
            polygon.vertices.map { $0.normal.dot(polygon.plane.normal) }
        }

        XCTAssertFalse(sidePolygons.isEmpty)
        XCTAssert(normalDots.allSatisfy { $0 > 0 }, """
        bad normals: \(normalDots.filter { $0 <= 0 }.count) / \(normalDots.count), \
        min: \(normalDots.min() ?? 0)
        """)
    }

    func testInsetLetterOExpandsInnerContour() throws {
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        let shape = try XCTUnwrap(Path.text("o", font: font).first)
        let before = shape.subpaths.sorted { $0.bounds.size.x < $1.bounds.size.x }
        let after = shape.inset(by: 0.1).subpaths.sorted { $0.bounds.size.x < $1.bounds.size.x }

        XCTAssertEqual(before.count, 2)
        XCTAssertEqual(after.count, 2)
        XCTAssertGreaterThan(after[0].bounds.size.x, before[0].bounds.size.x)
        XCTAssertLessThan(after[1].bounds.size.x, before[1].bounds.size.x)
    }

    func testInsetLetterHRemovesCollapsedCrossbar() throws {
        let font = CTFontCreateWithName("Helvetica" as CFString, 1, nil)
        let shape = try XCTUnwrap(Path.text("H", font: font).first)
        let inset = shape.inset(by: 0.047)

        XCTAssertEqual(inset.subpaths.count, 2)
        XCTAssertFalse(inset.orderedEdgesContainCrossings)
        XCTAssertTrue(Mesh.fill(inset).isWatertight)
    }

    func testInsetTextPathsAreValidAcrossDepthsAndDetails() throws {
        for character in ["h", "n", "m", "w", "y"] {
            for detail in textInsetDetails {
                for distance in positiveTextInsetDistances {
                    try assertInsetTextPathIsValid(character, by: distance, detail: detail)
                }
            }
        }
        for character in ["h", "n", "m"] {
            for detail in textInsetDetails {
                for distance in collapsedTextInsetDistances {
                    try assertInsetTextPathIsValid(character, by: distance, detail: detail)
                }
            }
        }
    }

    func testInsetLowercaseYDoesNotSplitBeforeCollapseAcrossDepthsAndDetails() throws {
        for detail in textInsetDetails {
            for distance in positiveTextInsetDistances {
                try assertInsetTextPathDoesNotSplit("y", by: distance, detail: detail)
            }
        }
    }

    func testOutsetLowercaseADoesNotCreateExtraCounterOrDisappear() throws {
        for distance in lowercaseAOutsetDistances {
            try assertOutsetLowercaseARetainsExpectedCounters(by: distance)
        }
    }

    func testOutsetLowercaseADoesNotDistortInnerLoopAtHigherDetails() throws {
        for detail in [4, 8] {
            try assertOutsetLowercaseARetainsExpectedCounters(by: -0.01, detail: detail)
        }
    }

    func testInsetLowercaseEIsValid() throws {
        let shape = try XCTUnwrap(Path.text("e", detail: 2).first)
        let inset = shape.inset(by: 0.01)

        XCTAssertFalse(inset.isEmpty)
        XCTAssertFalse(inset.orderedEdgesContainCrossings)
        XCTAssertTrue(inset.subpaths.allSatisfy(\.isClosed))
    }

    private func assertOutsetLowercaseARetainsExpectedCounters(
        by distance: Double,
        detail: Int = 2,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let context = "a detail \(detail), distance \(distance)"
        let shape = try XCTUnwrap(Path.text("a", detail: detail).first, file: file, line: line)
        let outset = shape.inset(by: distance)
        let sourceArea = abs(shape.subpaths.reduce(0.0) { $0 + $1.flattened().points.vectorArea.z })
        let outsetArea = abs(outset.subpaths.reduce(0.0) { $0 + $1.flattened().points.vectorArea.z })
        let meaningfulSubpaths = outset.subpaths.filter {
            abs($0.flattened().points.vectorArea.z) > distance * distance * 0.5
        }
        let sourceCounter = shape.subpaths
            .max { $0.flattened().points.vectorArea.z < $1.flattened().points.vectorArea.z }
        let outsetCounter = outset.subpaths
            .max { $0.flattened().points.vectorArea.z < $1.flattened().points.vectorArea.z }
        XCTAssertFalse(outset.isEmpty, context + ", empty", file: file, line: line)
        XCTAssertGreaterThan(outsetArea, sourceArea, context + ", area", file: file, line: line)
        XCTAssertLessThanOrEqual(meaningfulSubpaths.count, 2, context + ", extra counter", file: file, line: line)
        XCTAssertFalse(
            outset.hasLowercaseAOutsetCornerTags(notIn: shape),
            context + ", corner tags",
            file: file,
            line: line
        )
        XCTAssertFalse(outset.orderedEdgesContainCrossings, context + ", crossings", file: file, line: line)
        XCTAssertTrue(outset.subpaths.allSatisfy(\.isClosed), context + ", open subpath", file: file, line: line)
        XCTAssertNotNil(outsetCounter, context + ", missing counter", file: file, line: line)
        if let sourceCounter, let outsetCounter {
            XCTAssertGreaterThan(
                outsetCounter.bounds.size.x,
                sourceCounter.bounds.size.x * 0.5,
                context + ", counter width",
                file: file,
                line: line
            )
            XCTAssertGreaterThan(
                outsetCounter.bounds.size.y,
                sourceCounter.bounds.size.y * 0.5,
                context + ", counter height",
                file: file,
                line: line
            )
            XCTAssertFalse(
                outsetCounter.hasLongVerticalSplitArtifact,
                context + ", counter split",
                file: file,
                line: line
            )
        }
    }

    private func assertInsetTextPathDoesNotSplit(
        _ character: String,
        by distance: Double,
        detail: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let context = "\(character) detail \(detail), distance \(distance)"
        let shape = try XCTUnwrap(Path.text(character, detail: detail).first, file: file, line: line)
        let inset = shape.inset(by: distance)

        XCTAssertEqual(inset.subpaths.count, 1, context, file: file, line: line)
        XCTAssertTrue(inset.isClosed, context, file: file, line: line)
        XCTAssertFalse(inset.hasLongVerticalSplitArtifact, context, file: file, line: line)
        XCTAssertFalse(inset.orderedEdgesContainCrossings, context, file: file, line: line)
        XCTAssertTrue(inset.isContained(in: shape), context, file: file, line: line)
        XCTAssertTrue(Mesh.fill(inset).isWatertight, context, file: file, line: line)
    }

    private func assertInsetTextPathIsValid(
        _ character: String,
        by distance: Double,
        detail: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let context = "\(character) detail \(detail), distance \(distance)"
        let shape = try XCTUnwrap(Path.text(character, detail: detail).first, file: file, line: line)
        let inset = shape.inset(by: distance)

        XCTAssertFalse(inset.isEmpty, context, file: file, line: line)
        XCTAssertFalse(inset.orderedEdgesContainCrossings, context, file: file, line: line)
        XCTAssertTrue(inset.isContained(in: shape), context, file: file, line: line)
        XCTAssertTrue(Mesh.fill(inset).isWatertight, context, file: file, line: line)
    }

    func testInsetLowercaseHBeforeCollapseIsValid() throws {
        let shape = try XCTUnwrap(Path.text("h").first)
        let inset = shape.inset(by: 0.027)

        XCTAssertFalse(inset.orderedEdgesContainCrossings)
        XCTAssertTrue(inset.isContained(in: shape))
        XCTAssertTrue(Mesh.fill(inset).isWatertight)
    }

    func testInsetNumber3IsValidAtInflection() throws {
        let shape = try XCTUnwrap(Path.text("3").first)
        let inset = shape.inset(by: 0.03)

        XCTAssertFalse(inset.orderedEdgesContainCrossings)
        XCTAssertFalse(inset.orderedEdgesDoubleBack)
        XCTAssertTrue(inset.isContained(in: shape))
        XCTAssertTrue(Mesh.fill(inset).isWatertight)
    }

    func testInsetNumber3IsValidWhenCenterCollapses() throws {
        let shape = try XCTUnwrap(Path.text("3").first)
        let inset = shape.inset(by: 0.035)

        XCTAssertFalse(inset.isEmpty)
        XCTAssertTrue(inset.subpaths.allSatisfy(\.isClosed))
        XCTAssertFalse(inset.orderedEdgesContainCrossings)
        XCTAssertTrue(inset.isContained(in: shape))
        XCTAssertTrue(Mesh.fill(inset).isWatertight)
    }

    func testTextGenerationCanBeCancelled() {
        nonisolated(unsafe) var pathChecks = 0
        let paths = Path.text("Hello") {
            pathChecks += 1
            return true
        }
        nonisolated(unsafe) var meshChecks = 0
        let mesh = Mesh.text("Hello") {
            meshChecks += 1
            return true
        }

        XCTAssertTrue(paths.isEmpty)
        XCTAssertEqual(pathChecks, 1)
        XCTAssertEqual(mesh, .empty)
        XCTAssertEqual(meshChecks, 1)
    }
}

private extension Path {
    func isContained(in source: Path) -> Bool {
        guard let polygon = Polygon(source) else {
            return false
        }
        return subpaths.allSatisfy { subpath in
            let points = subpath.points.map(\.position)
            return zip(points, points.dropFirst()).allSatisfy { a, b in
                (0 ... 4).allSatisfy { step in
                    let t = Double(step) / 4
                    return polygon.intersects(a.lerp(b, t))
                }
            }
        }
    }

    func hasLowercaseAOutsetCornerTags(notIn source: Path) -> Bool {
        let bounds = bounds
        return orderedEdges.contains { edge in
            let midpoint = (edge.start + edge.end) / 2
            let dx = abs(edge.end.x - edge.start.x)
            let dy = abs(edge.end.y - edge.start.y)
            let isLongShallowMiddleCut = dx > bounds.size.x * 0.2 &&
                dy > bounds.size.y * 0.015 &&
                dy < bounds.size.y * 0.05 &&
                midpoint.x > bounds.min.x + bounds.size.x * 0.25 &&
                midpoint.x < bounds.min.x + bounds.size.x * 0.65 &&
                midpoint.y > bounds.min.y + bounds.size.y * 0.35 &&
                midpoint.y < bounds.min.y + bounds.size.y * 0.7
            let isCornerTag = dx > bounds.size.x * 0.08 &&
                dy > bounds.size.y * 0.035 &&
                edge.length > bounds.size.x * 0.1 &&
                midpoint.x > bounds.min.x + bounds.size.x * 0.45 &&
                midpoint.x < bounds.min.x + bounds.size.x * 0.85 &&
                midpoint.y > bounds.min.y + bounds.size.y * 0.25 &&
                midpoint.y < bounds.min.y + bounds.size.y * 0.7
            guard isLongShallowMiddleCut || isCornerTag else {
                return false
            }
            return !source.orderedEdges.contains { sourceEdge in
                abs(edge.direction.dot(sourceEdge.direction)) > 0.98 &&
                    edge.length < sourceEdge.length * 1.4 &&
                    sourceEdge.distance(from: edge) < bounds.size.x * 0.08
            }
        }
    }

    var hasLongVerticalSplitArtifact: Bool {
        let bounds = bounds
        return orderedEdges.contains { edge in
            let midpoint = (edge.start + edge.end) / 2
            let dx = abs(edge.end.x - edge.start.x)
            let dy = abs(edge.end.y - edge.start.y)
            return dx < 0.006 &&
                dy > bounds.size.y * 0.25 &&
                midpoint.x > bounds.min.x + bounds.size.x * 0.1 &&
                midpoint.x < bounds.min.x + bounds.size.x * 0.5 &&
                midpoint.y > bounds.min.y + bounds.size.y * 0.2 &&
                midpoint.y < bounds.min.y + bounds.size.y * 0.85
        }
    }

    var orderedEdgesDoubleBack: Bool {
        let subpaths = subpaths
        guard subpaths.count == 1 else {
            return subpaths.contains(where: \.orderedEdgesDoubleBack)
        }
        let edges = orderedEdges
        let count = isClosed ? edges.count : edges.count - 1
        guard count > 0 else {
            return false
        }
        for i in 0 ..< count {
            let first = edges[i].direction
            let second = edges[(i + 1) % edges.count].direction
            if first.dot(second) < -0.5,
               min(edges[i].length, edges[(i + 1) % edges.count].length) <= 0.03
            {
                return true
            }
        }
        return false
    }
}

#endif
