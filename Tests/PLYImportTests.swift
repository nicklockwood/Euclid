//
//  PLYImportTests.swift
//  EuclidTests
//
//  Created by Nick Lockwood on 09/11/2026.
//  Copyright © 2026 Nick Lockwood. All rights reserved.
//

@testable import Euclid
import XCTest

final class PLYImportTests: XCTestCase {
    func testNonplanarPLYFace() throws {
        let mesh = try XCTUnwrap(Mesh(plyString: """
        ply
        format ascii 1.0
        element vertex 5
        property float x
        property float y
        property float z
        element face 2
        property list uchar int vertex_indices
        end_header
        0 0 0
        1 0 0
        1 1 0.1
        0 1 0
        2 0 0
        4 0 1 2 3
        3 1 4 2
        """))
        XCTAssertEqual(mesh.triangulate().polygons.count, 3)
        XCTAssertEqual(mesh.bounds.min.x, 0)
    }

    func testDiffuseRGBAProperties() throws {
        var diffuse = source
        for name in ["red", "green", "blue", "alpha"] {
            diffuse = diffuse.replacingOccurrences(of: "property uchar \(name)", with: "property uchar diffuse_\(name)")
        }
        XCTAssertEqual(try XCTUnwrap(Mesh(plyString: diffuse)), Mesh(plyString: source))
    }

    func testCanonicalColorPropertiesTakePrecedenceOverDiffuseAliases() throws {
        let duplicate = source.replacingOccurrences(of: "property float confidence", with: "property uchar diffuse_red")
        XCTAssertEqual(try XCTUnwrap(Mesh(plyString: duplicate)), Mesh(plyString: source))
    }

    func testFacesBeforeVerticesAndMultilineListsPreserveOrder() throws {
        let source = """
        ply
        format ascii 1.0
        element face 1
        property list uchar int vertex_indices
        element vertex 3
        property float x
        property float y
        property float z
        property uchar diffuse_red
        element face 1
        property list uchar int vertex_indices
        end_header
        3 0
        1 2
        0 0 0 128
        1 0 0 64
        0 1 0 255
        3 0 2 1
        """
        let mesh = try XCTUnwrap(Mesh(plyString: source))
        XCTAssertEqual(mesh.polygons.count, 2)
        XCTAssertEqual(mesh.polygons[0].plane.normal, .unitZ)
        XCTAssertEqual(mesh.polygons[1].plane.normal, -.unitZ)
        let color = try XCTUnwrap(mesh.polygons[0].vertices.first { $0.position == .zero }?.color)
        XCTAssertEqual(color, Color(red: 128 / 255.0, green: 1, blue: 1))
        XCTAssertNil(Mesh(plyString: source + "\nextra_data"))
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "3 0\n1 2", with: "3 -1\n1 2")))
    }

    func testLazyLinesPreserveUnicodeAndPeeking() {
        var lines = StringLines("first α\r\n\rsecond β\u{85}third\u{2028}fourth\u{2029}fifth\u{b}sixth\u{c}last")
        XCTAssertEqual(lines.first.map(String.init), "first α")
        XCTAssertEqual(lines.first.map(String.init), "first α")
        var result = [String]()
        while let line = lines.popFirst() {
            result.append(String(line))
        }
        XCTAssertEqual(result, ["first α", "", "second β", "third", "fourth", "fifth", "sixth", "last"])
        XCTAssertNil(lines.popFirst())
    }

    func testNativeASCIIReadersPreserveUnicodeLineEndings() throws {
        let cube = Mesh.cube()
        let readers: [(String, (String) -> Mesh?)] = [
            (cube.objString(), { Mesh(objString: $0) }),
            (cube.offString(), { Mesh(offString: $0) }),
            (cube.stlString(), { Mesh(stlString: $0) }),
            (cube.plyString(), { Mesh(plyString: $0) }),
        ]
        for (text, read) in readers {
            let expected = try XCTUnwrap(read(text))
            for newline in ["\r\n", "\r", "\u{85}", "\u{2028}", "\u{2029}"] {
                XCTAssertEqual(read(text.replacingOccurrences(of: "\n", with: newline)), expected)
            }
        }
    }

    #if canImport(SceneKit)

    func testBinaryPLYFallbackPreservesSRGB() throws {
        for bigEndian in [false, true] {
            let header = """
            ply
            format binary_\(bigEndian ? "big" : "little")_endian 1.0
            element vertex 3
            property float x
            property float y
            property float z
            property uchar red
            property uchar green
            property uchar blue
            element face 1
            property list uchar int vertex_indices
            end_header

            """
            var data = Data(header.utf8)
            func append(_ bits: UInt32) {
                var value = bigEndian ? bits.bigEndian : bits.littleEndian
                withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
            }
            for position: [Float] in [[0, 0, 0], [1, 0, 0], [0, 1, 0]] {
                position.forEach { append($0.bitPattern) }
                data.append(contentsOf: [128, 64, 191])
            }
            data.append(3)
            [UInt32(0), 1, 2].forEach(append)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ply")
            defer { try? FileManager.default.removeItem(at: url) }
            try data.write(to: url)
            let mesh = try Mesh(url: url)
            let vertices = try XCTUnwrap(mesh.polygons.first?.vertices)
            XCTAssertEqual(vertices.count, 3)
            for vertex in vertices {
                XCTAssertEqual(vertex.color.red, 128 / 255.0, accuracy: 1e-6)
                XCTAssertEqual(vertex.color.green, 64 / 255.0, accuracy: 1e-6)
                XCTAssertEqual(vertex.color.blue, 191 / 255.0, accuracy: 1e-6)
                XCTAssertEqual(vertex.color.alpha, 1)
            }
        }
    }

    #endif

    private let source = """
    ply
    format ascii 1.0
    comment end_header in a comment is not the header terminator
    element vertex 3
    property uchar alpha
    property float x
    property float y
    property float z
    property uchar blue
    property uchar red
    property uchar green
    property float confidence
    property float nx
    property float ny
    property float nz
    property float s
    property float t
    element edge 1
    property list uchar int endpoints
    element face 1
    property float quality
    property list uchar int vertex_indices
    end_header
    102 0 0 0 191 128 64 0.9 0 0 1 0 0
    204 1 0 0 32 64 128 0.8 0 0 1 1 0
    153 0 1 0 255 255 255 0.7 0 0 1 0 1
    2 0 1
    0.9 3 0 1 2
    """

    func testPreservesRGBAUVsAndNormalsWithReorderedProperties() throws {
        let mesh = try XCTUnwrap(Mesh(plyString: source))
        let polygon = try XCTUnwrap(mesh.polygons.first)
        XCTAssertEqual(polygon.vertices.count, 3)
        let vertex = try XCTUnwrap(polygon.vertices.first { $0.position == .zero })
        XCTAssertEqual(vertex.color.red, 128 / 255.0, accuracy: 1e-8)
        XCTAssertEqual(vertex.color.green, 64 / 255.0, accuracy: 1e-8)
        XCTAssertEqual(vertex.color.blue, 191 / 255.0, accuracy: 1e-8)
        XCTAssertEqual(vertex.color.alpha, 0.4, accuracy: 1e-8)
        let second = try XCTUnwrap(polygon.vertices.first { $0.position == .unitX })
        XCTAssertEqual(second.texcoord, .unitX)
        XCTAssertEqual(second.normal, .unitZ)
        XCTAssertEqual(second.color.alpha, 0.8, accuracy: 1e-8)
    }

    func testFloatingPointColorsAreNotDividedBy255() throws {
        var text = source
        for name in ["alpha", "red", "green", "blue"] {
            text = text.replacingOccurrences(of: "property uchar \(name)", with: "property float \(name)")
        }
        text = text.replacingOccurrences(of: "102 0 0 0 191 128 64", with: "0.4 0 0 0 0.75 0.5 0.25")
        let mesh = try XCTUnwrap(Mesh(plyString: text))
        let color = try XCTUnwrap(mesh.polygons.first?.vertices.first { $0.position == .zero }?.color)
        XCTAssertEqual(color, Color(red: 0.5, green: 0.25, blue: 0.75, alpha: 0.4))
    }

    func testURLImportUsesNativePLYReader() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ply")
        defer { try? FileManager.default.removeItem(at: url) }
        try source.write(to: url, atomically: true, encoding: .utf8)
        XCTAssertEqual(try Mesh(url: url), Mesh(plyString: source))
    }

    func testRejectsBinaryAndUnsupportedVersions() {
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "ascii 1.0", with: "binary_little_endian 1.0")))
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "ascii 1.0", with: "ascii 2.0")))
    }

    func testRejectsInvalidHeader() {
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "ply\n", with: "ply_invalid\n")))
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "\nend_header\n", with: "\n")))
    }

    func testRejectsTruncatedDataAndInvalidIndices() {
        XCTAssertNil(Mesh(plyString: String(source.dropLast(2))))
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "0.9 3 0 1 2", with: "0.9 3 0 1 3")))
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "0.9 3 0 1 2", with: "0.9 3 -1 1 2")))
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "0.9 3 0 1 2", with: "0.9 3 0.5 1 2")))
    }

    func testRejectsInvalidCountsAndNonFiniteValues() {
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "element vertex 3", with: "element vertex -1")))
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "2 0 1\n", with: "-1 0 1\n")))
        XCTAssertNil(Mesh(plyString: source.replacingOccurrences(of: "102 0 0 0", with: "102 nan 0 0")))
    }

    func testAcceptsCRLFLineEndings() {
        XCTAssertEqual(Mesh(plyString: source.replacingOccurrences(of: "\n", with: "\r\n")), Mesh(plyString: source))
    }

    func testWindingRepairIsOptIn() throws {
        let source = """
        ply
        format ascii 1.0
        element vertex 4
        property float x
        property float y
        property float z
        element face 2
        property list uchar int vertex_indices
        end_header
        0 0 0
        1 0 0
        0 1 0
        1 1 0
        3 0 1 2
        3 1 2 3
        """
        let original = try XCTUnwrap(Mesh(plyString: source))
        XCTAssertLessThan(original.polygons[0].plane.normal.dot(original.polygons[1].plane.normal), 0)
        let repaired = try XCTUnwrap(Mesh(plyString: source, options: .init(repairWinding: true)))
        XCTAssertGreaterThan(repaired.polygons[0].plane.normal.dot(repaired.polygons[1].plane.normal), 0)
        XCTAssertFalse(original.hasVertexColors)
    }
}
