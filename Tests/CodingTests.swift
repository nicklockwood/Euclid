//
//  CodingTests.swift
//  EuclidTests
//
//  Created by Nick Lockwood on 20/11/2020.
//  Copyright © 2020 Nick Lockwood. All rights reserved.
//

@testable import Euclid
import XCTest

final class CodingTests: XCTestCase {
    private func decode<T: Decodable>(_ string: String) throws -> T {
        let data = string.data(using: .utf8)!
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func encode(_ value: some Encodable) throws -> String {
        let data = try JSONEncoder().encode(value)
        return String(data: data, encoding: .utf8)!
    }

    // MARK: Shape options

    func testShapeOptionsEncodeAsStringsAndDecodeBothFormats() {
        func check<T: Codable & CaseIterable & RawRepresentable>(_ type: T.Type) where T.RawValue == String {
            for value in type.allCases {
                let string = "\"\(value.rawValue)\""
                let legacy = "{\(string):{}}"
                XCTAssertEqual(try encode(value), string)
                XCTAssertEqual(try (decode(string) as T).rawValue, value.rawValue)
                XCTAssertEqual(try (decode(legacy) as T).rawValue, value.rawValue)
            }
        }
        check(Mesh.Faces.self)
        check(Mesh.WrapMode.self)
        check(Path.Alignment.self)
    }

    func testShapeOptionDecodingRejectsInvalidValues() {
        for input in [#""unknown""#, #"{"unknown":{}}"#, #"{"tube":{},"box":{}}"#, #"{"tube":0}"#] {
            XCTAssertThrowsError(try decode(input) as Mesh.WrapMode)
        }
    }

    // MARK: Angle

    func testDecodingAngle() {
        XCTAssertEqual(try decode("[2]"), [Angle.radians(2)])
    }

    func testDecodingAngle2() {
        XCTAssertEqual(try decode("{\"radians\": 2}"), Angle.radians(2))
    }

    func testDecodingAngle3() {
        XCTAssertEqual(try decode("{\"degrees\": 180}"), Angle.pi)
    }

    // MARK: Vector

    func testDecodingVector3() {
        XCTAssertEqual(try decode("[1, 2, 3]"), [1, 2, 3])
    }

    func testDecodingVector2() {
        XCTAssertEqual(try decode("[1, 2]"), Vector(1, 2, 0))
    }

    func testDecodingKeyedVector() {
        XCTAssertEqual(try decode("{\"z\": 1}"), Vector(0, 0, 1))
    }

    func testDecodingInvalidVectors() {
        XCTAssertThrowsError(try decode("[1]") as Vector)
    }

    func testEncodingVector3() {
        XCTAssertEqual(try encode(Vector(1, 2, 3)), "[1,2,3]")
    }

    func testEncodingVector2() {
        XCTAssertEqual(try encode(Vector(1, 2, 0)), "[1,2]")
    }

    // MARK: Vertex

    func testDecodingVertex() {
        XCTAssertEqual(try decode("""
        {
            "position": [1, 2, 2],
            "normal": [1, 0, 0],
            "texcoord": [0, 1]
        }
        """), Vertex(1, 2, 2, normal: .unitX, texcoord: .unitY))
    }

    func testDecodingVertexWithColor() {
        XCTAssertEqual(try decode("""
        {
            "position": [1, 2, 2],
            "normal": [1, 0, 0],
            "texcoord": [0, 1],
            "color": [1, 0, 0],
        }
        """), Vertex(1, 2, 2, normal: .unitX, texcoord: .unitY, color: .red))
    }

    func testDecodingVertexWithLegacyKeyedColor() {
        XCTAssertEqual(try decode("""
        {
            "position": [1, 2, 2],
            "normal": [1, 0, 0],
            "texcoord": [0, 1],
            "color": {"r": 1, "g": 0.5, "b": 0, "a": 0.25}
        }
        """), Vertex(
            1, 2, 2,
            normal: .unitX,
            texcoord: .unitY,
            color: Color(red: 1, green: 0.5, blue: 0, alpha: 0.25)
        ))
    }

    func testDecodingVertexWithTexcoord3D() {
        XCTAssertEqual(try decode("""
        {
            "position": [1, 2, 2],
            "normal": [1, 0, 0],
            "texcoord": [0, 1, 2]
        }
        """), Vertex(1, 2, 2, normal: .unitX, texcoord: [0, 1, 2]))
    }

    func testDecodingFlattenedVertex() {
        XCTAssertEqual(
            try decode("[1, 2, 2, 1, 0, 0, 0, 1]"),
            Vertex(1, 2, 2, normal: .unitX, texcoord: .unitY)
        )
    }

    func testDecodingFlattenedVertexWithOpaqueColor() {
        XCTAssertEqual(
            try decode("[1, 2, 2, 1, 0, 0, 0, 1, 0, 1, 0, 0]"),
            Vertex(1, 2, 2, normal: .unitX, texcoord: .unitY, color: .red)
        )
    }

    func testDecodingFlattenedVertexWithTranslucentColor() {
        XCTAssertEqual(
            try decode("[1, 2, 2, 1, 0, 0, 0, 1, 0, 1, 0, 0, 0.5]"),
            Vertex(1, 2, 2, normal: .unitX, texcoord: .unitY, color: Color(red: 1, green: 0, blue: 0, alpha: 0.5))
        )
    }

    func testDecodingFlattenedVertexWithTexcoord3D() {
        XCTAssertEqual(
            try decode("[1, 2, 2, 1, 0, 0, 0, 1, 2]"),
            Vertex(1, 2, 2, normal: .unitX, texcoord: [0, 1, 2])
        )
    }

    func testEncodingVertex() {
        XCTAssertEqual(
            try encode(Vertex(1, 2, 2, normal: .unitX, texcoord: .unitY)),
            "[1,2,2,1,0,0,0,1]"
        )
    }

    func testEncodingVertexWithTexcoord3D() {
        XCTAssertEqual(
            try encode(Vertex(1, 2, 2, normal: .unitX, texcoord: [0, 1, 2])),
            "[1,2,2,1,0,0,0,1,2]"
        )
    }

    func testDecodingVertexWithoutTexcoord() {
        XCTAssertEqual(try decode("""
        {
            "position": [1, 2, 2],
            "normal": [1, 0, 0]
        }
        """), Vertex(1, 2, 2, normal: .unitX, texcoord: .zero))
    }

    func testDecodingFlattenedVertexWithoutTexcoord() {
        XCTAssertEqual(
            try decode("[1, 2, 2, 1, 0, 0]"),
            Vertex(1, 2, 2, normal: .unitX)
        )
    }

    func testEncodingVertexWithoutTexcoordOrColor() {
        XCTAssertEqual(
            try encode(Vertex(1, 2, 2, normal: .unitX)),
            "[1,2,2,1,0,0]"
        )
    }

    func testEncodingVertex2DWithoutTexcoord() {
        XCTAssertEqual(
            try encode(Vertex(1, 2, normal: .unitX)),
            "[1,2,0,1,0,0]"
        )
    }

    func testDecodingVertexWithoutNormal() {
        XCTAssertEqual(try decode("""
        {
            "position": [1, 2, 2],
            "texcoord": [1, 0]
        }
        """), Vertex(1, 2, 2, texcoord: .unitX))
    }

    func testDecodingVertexWithoutNormalWithTexcoord3D() {
        XCTAssertEqual(try decode("""
        {
            "position": [1, 2, 2],
            "texcoord": [1, 0, 2]
        }
        """), Vertex(1, 2, 2, texcoord: [1, 0, 2]))
    }

    func testDecodingFlattenedVertexWithoutNormal() {
        XCTAssertEqual(try decode("[1, 2, 2]"), Vertex(1, 2, 2))
    }

    func testDecodingVertexWithInvalidNormal() {
        XCTAssertEqual(try decode("""
        {
            "position": [1, 2, 2],
            "normal": [1, 2, 2]
        }
        """), Vertex(
            1, 2, 2,
            normal: [0.3333333333333333, 0.6666666666666666, 0.6666666666666666],
            texcoord: .zero
        ))
    }

    func testEncodingVertexWithoutNormal() {
        XCTAssertEqual(
            try encode(Vertex(1, 2, 2)),
            "[1,2,2]"
        )
    }

    func testEncodingVertex2DWithoutNormal() {
        XCTAssertEqual(
            try encode(Vertex(1, 2)),
            "[1,2]"
        )
    }

    func testEncodeDecodeVertexWithTexcoordButWithoutNormal() throws {
        let vertex = Vertex(.zero, .zero, .unitY)
        let encoded = try encode(vertex)
        XCTAssertEqual(encoded, "[0,0,0,0,0,0,0,1]")
        XCTAssertEqual(try decode(encoded), vertex)
    }

    func testEncodingVertex2DWithOpaqueColor() {
        XCTAssertEqual(
            try encode(Vertex(
                1, 2,
                normal: [1, 0, 0],
                texcoord: [0, 1],
                color: .green
            )),
            "[1,2,0,1,0,0,0,1,0,0,1,0]"
        )
    }

    func testEncodingVertex3DWithTranslucentColor() {
        XCTAssertEqual(
            try encode(Vertex(
                1, 2, 2,
                normal: [1, 0, 0],
                texcoord: [0, 1],
                color: [0, 1, 0, 0.5]
            )),
            "[1,2,2,1,0,0,0,1,0,0,1,0,0.5]"
        )
    }

    func testEncodeDecodeVertexWithZeroTexcoord() throws {
        let vertex = Vertex(.zero, .unitY, .zero, .black)
        let encoded = try encode(vertex)
        XCTAssertEqual(encoded, "[0,0,0,0,1,0,0,0,0,0,0,0]")
        XCTAssertEqual(try decode(encoded), vertex)
    }

    func testEncodeDecodeVertexWithZeroNormalAndTexcoord() throws {
        let vertex = Vertex(.zero, .zero, .zero, .black)
        let encoded = try encode(vertex)
        XCTAssertEqual(encoded, "[0,0,0,0,0,0,0,0,0,0,0,0]")
        XCTAssertEqual(try decode(encoded), vertex)
    }

    // MARK: Plane

    func testDecodingKeyedPlane() {
        XCTAssertEqual(try decode("""
        {
            "normal": [0, 0, 1],
            "w": 1
        }
        """), Plane(normal: .unitZ, w: 1))
    }

    func testDecodingUnkeyedPlane() {
        XCTAssertEqual(try decode("[0, 0, 1, 0]"), Plane(normal: .unitZ, w: 0))
    }

    func testDecodingKeyedPlaneWithZeroNormalThrows() {
        XCTAssertThrowsError(try decode("""
        {
            "normal": [0, 0, 0],
            "w": 1
        }
        """) as Plane)
    }

    func testDecodingUnkeyedPlaneWithZeroNormalThrows() {
        XCTAssertThrowsError(try decode("[0, 0, 0, 1]") as Plane)
    }

    func testEncodingPlane() {
        XCTAssertEqual(try encode(Plane(normal: .unitZ, w: 0)), "[0,0,1,0]")
    }

    // MARK: Line

    func testDecodingKeyedLine() {
        XCTAssertEqual(try decode("""
        {
            "origin": [0, 0, 1],
            "direction": [0, 1, 0]
        }
        """), Line(origin: .unitZ, direction: .unitY))
    }

    func testDecodingKeyedZeroLengthLine() {
        XCTAssertThrowsError(try decode("""
        {
            "origin": [0, 0, 1],
            "direction": [0, 0, 0]
        }
        """) as Line)
    }

    func testDecodingUnkeyedLine() {
        XCTAssertEqual(
            try decode("[0, 0, 1, 0, 1, 0]"),
            Line(origin: .unitZ, direction: .unitY)
        )
    }

    func testDecodingUnkeyedZeroLengthLine() {
        XCTAssertThrowsError(try decode("[0, 0, 1, 0, 0, 0]") as Line)
    }

    func testEncodingLine() {
        XCTAssertEqual(
            try encode(Line(origin: .unitZ, direction: .unitY)),
            "[0,0,1,0,1,0]"
        )
    }

    // MARK: LineSegment

    func testDecodingKeyedLineSegment() {
        XCTAssertEqual(try decode("""
        {
            "start": [0, 0, 1],
            "end": [0, 1, 0]
        }
        """), LineSegment(start: .unitZ, end: .unitY))
    }

    func testDecodingKeyedZeroLengthLineSegment() {
        XCTAssertThrowsError(try decode("""
        {
            "start": [0, 0, 1],
            "end": [0, 0, 1]
        }
        """) as LineSegment)
    }

    func testDecodingUnkeyedLineSegment() {
        XCTAssertEqual(
            try decode("[0, 0, 1, 0, 1, 0]"),
            LineSegment(start: .unitZ, end: .unitY)
        )
    }

    func testDecodingUnkeyedZeroLengthLineSegment() {
        XCTAssertThrowsError(try decode("[0, 0, 1, 0, 0, 1]") as LineSegment)
    }

    func testEncodingLineSegment() {
        XCTAssertEqual(
            try encode(LineSegment(start: .unitZ, end: .unitY)),
            "[0,0,1,0,1,0]"
        )
    }

    // MARK: Polygon

    func testDecodingPolygon() {
        XCTAssertEqual(try decode("""
        {
            "vertices": [
                {
                    "position": [0, 0],
                    "normal": [0, 0, 1],
                    "texcoord": [0, 1],
                },
                {
                    "position": [1, 0],
                    "normal": [0, 0, 1],
                    "texcoord": [1, 1],
                },
                {
                    "position": [1, 1],
                    "normal": [0, 0, 1],
                    "texcoord": [1, 0],
                }
            ]
        }
        """), Polygon([
            Vertex(0, 0, normal: .unitZ, texcoord: [0, 1]),
            Vertex(1, 0, normal: .unitZ, texcoord: [1, 1]),
            Vertex(1, 1, normal: .unitZ, texcoord: [1, 0]),
        ]))
    }

    func testDecodingUnkeyedPolygon() {
        XCTAssertEqual(try decode("""
        [
            {
                "position": [0, 0],
                "normal": [0, 0, 1],
            },
            {
                "position": [1, 0],
                "normal": [0, 0, 1],
            },
            {
                "position": [1, 1],
                "normal": [0, 0, 1],
            },
        ]
        """), Polygon([
            Vertex(0, 0, normal: .unitZ),
            Vertex(1, 0, normal: .unitZ),
            Vertex(1, 1, normal: .unitZ),
        ]))
    }

    func testDecodingUnkeyedPolygonWithUnkeyedVertices() {
        XCTAssertEqual(try decode("""
        [
            [0, 0, 0, 0, 0, 1],
            [1, 0, 0, 0, 0, 1],
            [1, 1, 0, 0, 0, 1],
        ]
        """), Polygon([
            Vertex(0, 0, normal: .unitZ),
            Vertex(1, 0, normal: .unitZ),
            Vertex(1, 1, normal: .unitZ),
        ]))
    }

    func testDecodingPolygonWithPlane() {
        XCTAssertEqual(
            try decode("""
            {
                "vertices": [
                    {
                        "position": [0, 0],
                        "normal": [0, 0, 1],
                    },
                    {
                        "position": [1, 0],
                        "normal": [0, 0, 1],
                    },
                    {
                        "position": [1, 1],
                        "normal": [0, 0, 1],
                    }
                ],
                "plane": [0, 0, 1, 0]
            }
            """),
            Polygon(
                unchecked: [
                    Vertex(0, 0, normal: .unitZ),
                    Vertex(1, 0, normal: .unitZ),
                    Vertex(1, 1, normal: .unitZ),
                ],
                plane: .xy
            )
        )
    }

    func testDecodingPolygonWithoutNormals() {
        XCTAssertEqual(try decode("""
        {
            "vertices": [
                {
                    "position": [0, 0],
                    "texcoord": [0, 1],
                },
                {
                    "position": [1, 0],
                    "texcoord": [1, 1],
                },
                {
                    "position": [1, 1],
                    "texcoord": [1, 0],
                }
            ]
        }
        """), Polygon([
            Vertex(0, 0, normal: .unitZ, texcoord: [0, 1]),
            Vertex(1, 0, normal: .unitZ, texcoord: [1, 1]),
            Vertex(1, 1, normal: .unitZ, texcoord: [1, 0]),
        ]))
    }

    func testDecodingUnkeyedPolygonWithUnkeyedVerticesWithoutVertexNormal() {
        XCTAssertEqual(try decode("""
        [
            [0, 0],
            [1, 0],
            [1, 1],
        ]
        """), Polygon([
            Vertex(0, 0, normal: .unitZ),
            Vertex(1, 0, normal: .unitZ),
            Vertex(1, 1, normal: .unitZ),
        ]))
    }

    func testEncodingPolygonWithTexcoordsWhereVertexNormalsMatchPlane() throws {
        let polygon = Polygon(
            unchecked: [
                Vertex(0, 0, 1, normal: .unitZ, texcoord: [0, 1]),
                Vertex(1, 0, 1, normal: .unitZ, texcoord: [1, 1]),
                Vertex(1, 1, 1, normal: .unitZ, texcoord: [1, 0]),
            ],
            plane: Plane(normal: .unitZ, w: 1)
        )
        let encoded = try encode(polygon)
        XCTAssertEqual(try decode(encoded), polygon)
        XCTAssertEqual(encoded, "[[0,0,1,0,0,1,0,1],[1,0,1,0,0,1,1,1],[1,1,1,0,0,1,1,0]]")
    }

    func testEncodingPolygonWithoutTexcoordsWhereVertexNormalsMatchPlane() throws {
        let polygon = Polygon(
            unchecked: [
                Vertex(0, 0, 1, normal: .unitZ),
                Vertex(1, 0, 1, normal: .unitZ),
                Vertex(1, 1, 1, normal: .unitZ),
            ],
            plane: Plane(normal: .unitZ, w: 1)
        )
        let encoded = try encode(polygon)
        XCTAssertEqual(try decode(encoded), polygon)
        XCTAssertEqual(encoded, "[[0,0,1],[1,0,1],[1,1,1]]")
    }

    func testEncodingPolygonWhereVertexNormalsDoNotMatchPlane() throws {
        let polygon = Polygon(
            unchecked: [
                Vertex(0, 0, 1, normal: -.unitZ),
                Vertex(1, 0, 1, normal: -.unitZ),
                Vertex(1, 1, 1, normal: -.unitZ),
            ],
            plane: Plane(normal: [0, 0, 1], w: 1)
        )
        let encoded = try encode(polygon)
        XCTAssertEqual(try decode(encoded), polygon)
        XCTAssertEqual(encoded, "[[0,0,1,-0,-0,-1],[1,0,1,-0,-0,-1],[1,1,1,-0,-0,-1]]")
    }

    // MARK: Material

    func testEncodingPolygonWithNilMaterial() throws {
        let polygon = Polygon(.square(), material: nil)
        let encoded = try encode(polygon)
        let decoded = try decode(encoded) as Euclid.Polygon
        XCTAssertNil(decoded.material)
    }

    func testEncodingPolygonWithStringMaterial() throws {
        let polygon = Polygon(.square(), material: "foo")
        let encoded = try encode(polygon)
        let decoded = try decode(encoded) as Euclid.Polygon
        XCTAssertEqual(decoded.material, polygon?.material)
    }

    func testEncodingPolygonWithIntMaterial() throws {
        let polygon = Polygon(.square(), material: 5)
        let encoded = try encode(polygon)
        let decoded = try decode(encoded) as Euclid.Polygon
        XCTAssertEqual(decoded.material, polygon?.material)
    }

    func testEncodingPolygonWithDataMaterial() throws {
        let polygon = Polygon(.square(), material: "foo".data(using: .utf8))
        let encoded = try encode(polygon)
        let decoded = try decode(encoded) as Euclid.Polygon
        XCTAssertEqual(decoded.material, polygon?.material)
    }

    func testEncodingPolygonWithUnsupportedMaterial() throws {
        struct Foo: Hashable {}
        let polygon = Polygon(.square(), material: Foo())
        XCTAssertThrowsError(try encode(polygon))
    }

    func testEncodingPolygonWithColorMaterial() throws {
        let polygon = Polygon(.square(), material: Color.red)
        let encoded = try encode(polygon)
        let decoded = try decode(encoded) as Euclid.Polygon
        XCTAssertEqual(decoded.material, polygon?.material)
    }

    func testDecodingPolygonWithLegacyKeyedColorMaterial() throws {
        let decoded = try decode("""
        [
            [[0, 0], [1, 0], [1, 1]],
            [0, 0, 1, 0],
            {"color": {"r": 1, "g": 0.5, "b": 0, "a": 0.25}}
        ]
        """) as Euclid.Polygon
        XCTAssertEqual(decoded.material as? Color, Color(red: 1, green: 0.5, blue: 0, alpha: 0.25))
    }

    func testEncodingPolygonWithOSColorMaterial() throws {
        #if canImport(UIKit)
        let polygon = Polygon(.square(), material: UIColor.red)
        XCTAssertEqual(polygon?.material, polygon?.material)
        #elseif canImport(AppKit)
        let polygon = Polygon(.square(), material: NSColor.red)
        #else
        let polygon = Polygon(.square())
        #endif
        let encoded = try encode(polygon)
        let decoded = try decode(encoded) as Euclid.Polygon
        XCTAssertEqual(decoded.material, polygon?.material)
    }

    // MARK: Color

    func testDecodingRGBAColor() {
        XCTAssertEqual(try decode("[1, 0, 0, 0.5]"), Color.red.withAlphaComponent(0.5))
    }

    func testEncodingRGBAColor() {
        XCTAssertEqual(try encode(Color.gray.withAlphaComponent(0.5)), "[0.5,0.5,0.5,0.5]")
    }

    func testDecodingRGBColor() {
        XCTAssertEqual(try decode("[1, 1, 0]"), Color.yellow)
    }

    func testDecodingKeyedColor() {
        XCTAssertEqual(try decode("""
        {"red": 1, "green": 0.5, "blue": 0, "alpha": 0.25}
        """), Color(red: 1, green: 0.5, blue: 0, alpha: 0.25))
    }

    func testDecodingLegacyKeyedColor() {
        XCTAssertEqual(try decode("""
        {"r": 1, "g": 0.5, "b": 0, "a": 0.25}
        """), Color(red: 1, green: 0.5, blue: 0, alpha: 0.25))
    }

    func testEncodingRGBColor() {
        XCTAssertEqual(try encode(Color.cyan), "[0,1,1]")
    }

    func testDecodingInvalidColor() {
        XCTAssertThrowsError(try decode("[1]") as Color)
    }

    // MARK: Mesh

    func testDecodingMesh() {
        XCTAssertEqual(
            try decode("""
            {
                "polygons": [
                    {
                        "vertices": [
                            {
                                "position": [0, 0],
                                "normal": [0, 0, 1],
                            },
                            {
                                "position": [1, 0],
                                "normal": [0, 0, 1],
                            },
                            {
                                "position": [1, 1],
                                "normal": [0, 0, 1],
                            }
                        ]
                    }
                ]
            }
            """),
            Mesh([
                Polygon(
                    unchecked: [
                        Vertex(0, 0, normal: .unitZ),
                        Vertex(1, 0, normal: .unitZ),
                        Vertex(1, 1, normal: .unitZ),
                    ],
                    plane: .xy
                ),
            ])
        )
    }

    func testEncodingMeshWithoutMaterial() throws {
        let mesh = Mesh.extrude(.square())
        let encoded = try encode(mesh)
        let decoded = try decode(encoded) as Euclid.Mesh
        XCTAssertEqual(decoded, mesh)
    }

    func testEncodingMeshWithMaterial() throws {
        let mesh = Mesh.extrude(.square(), material: "foo")
        let encoded = try encode(mesh)
        let decoded = try decode(encoded) as Euclid.Mesh
        XCTAssertEqual(decoded, mesh)
    }

    func testEncodingMeshWithMixedMaterials() throws {
        let mesh = Mesh([
            Polygon(.square(), material: "foo"),
            Polygon(.square()),
            Polygon(.square(), material: "bar"),
        ].compactMap { $0 })
        let encoded = try encode(mesh)
        let decoded = try decode(encoded) as Euclid.Mesh
        XCTAssertEqual(decoded, mesh)
    }

    // MARK: PathPoint

    func testPathPointWithTextureAndColorRoundTrips() throws {
        for texcoord in [Vector(0.4, 0.7), Vector(0.4, 0.7, 0.2)] {
            for alpha in [0.5, 1] {
                let color = Color(red: 0.1, green: 0.2, blue: 0.3, alpha: alpha)
                for curved in [false, true] {
                    let point = PathPoint([1, 2, 3], texcoord: texcoord, color: color, isCurved: curved)
                    XCTAssertEqual(try decode(encode(point)), point)
                }
            }
        }
    }

    func testLegacyPathPointWithTextureAndOpaqueColor() throws {
        XCTAssertEqual(try decode("[1,2,3,4,5,1,0,0]"), PathPoint.point([1, 2, 3], texcoord: [4, 5], color: .red))
        XCTAssertEqual(try decode("[1,2,3,4,5,1,0,0,true]"), PathPoint.curve([1, 2, 3], texcoord: [4, 5], color: .red))
    }

    func testDecodingPathPoint2D() {
        XCTAssertEqual(try decode("[1, 2]"), PathPoint(1, 2))
    }

    func testEncodingPathPoint2D() throws {
        let encoded = try encode(PathPoint(1, 2))
        XCTAssertEqual(encoded, "[1,2]")
    }

    func testDecodingPathPoint3D() {
        XCTAssertEqual(try decode("[1, 2, 3]"), PathPoint(1, 2, 3))
    }

    func testEncodingPathPoint3D() throws {
        let encoded = try encode(PathPoint(1, 2, 3))
        XCTAssertEqual(encoded, "[1,2,3]")
    }

    func testDecodingCurvedPathPoint2D() {
        XCTAssertEqual(try decode("[1, 2, true]"), PathPoint.curve(1, 2))
    }

    func testEncodingCurvedPathPoint2D() throws {
        let encoded = try encode(PathPoint.curve(1, 2))
        XCTAssertEqual(encoded, "[1,2,true]")
    }

    func testDecodingCurvedPathPoint3D() {
        XCTAssertEqual(try decode("[1, 2, 3, true]"), PathPoint.curve(1, 2, 3))
    }

    func testEncodingCurvedPathPoint3D() throws {
        let encoded = try encode(PathPoint.curve(1, 2, 3))
        XCTAssertEqual(encoded, "[1,2,3,true]")
    }

    func testDecodingPathPoint2DWithTexcoord() {
        XCTAssertEqual(
            try decode("[1, 2, 3, 4]"),
            PathPoint(1, 2, texcoord: [3, 4])
        )
    }

    func testEncodingPathPoint2DWithTexcoord() throws {
        let encoded = try encode(PathPoint(1, 2, texcoord: [3, 4]))
        XCTAssertEqual(encoded, "[1,2,3,4]")
    }

    func testEncodingPathPoint2DWithTexcoord3D() throws {
        let encoded = try encode(PathPoint(1, 2, texcoord: [3, 4, 5]))
        XCTAssertEqual(encoded, "[1,2,0,3,4,5]")
    }

    func testEncodingPathPoint2DWithOpaqueColor() throws {
        let encoded = try encode(PathPoint(1, 2, color: .red))
        XCTAssertEqual(encoded, "[1,2,0,1,0,0,1]")
    }

    func testDecodingPathPoint3DWithTexcoord() {
        XCTAssertEqual(
            try decode("[1, 2, 3, 4, 5]"),
            PathPoint(1, 2, 3, texcoord: [4, 5])
        )
    }

    func testDecodingPathPoint3DWithOpaqueColor() {
        XCTAssertEqual(
            try decode("[1, 2, 3, 1, 0, 0, 1]"),
            PathPoint(1, 2, 3, color: .red)
        )
    }

    func testDecodingPathPoint3DWithTranslucentColor() {
        XCTAssertEqual(
            try decode("[1, 2, 3, 1, 0, 0, 0.5]"),
            PathPoint(1, 2, 3, color: .red.withAlphaComponent(0.5))
        )
    }

    func testDecodingPathPoint3DWithTexcoord3D() {
        XCTAssertEqual(
            try decode("[1, 2, 3, 4, 5, 6]"),
            PathPoint(1, 2, 3, texcoord: [4, 5, 6])
        )
    }

    func testEncodingPathPoint3DWithTexcoord() throws {
        let encoded = try encode(PathPoint(1, 2, 3, texcoord: [4, 5]))
        XCTAssertEqual(encoded, "[1,2,3,4,5]")
    }

    func testEncodingPathPoint3DWithTexcoord3D() throws {
        let encoded = try encode(PathPoint(1, 2, 3, texcoord: [4, 5, 6]))
        XCTAssertEqual(encoded, "[1,2,3,4,5,6]")
    }

    func testDecodingCurvedPathPoint2DWithTexcoord() {
        XCTAssertEqual(
            try decode("[1, 2, 3, 4, true]"),
            PathPoint.curve(1, 2, texcoord: [3, 4])
        )
    }

    func testDecodingCurvedPathPoint2DWithOpaqueColor() {
        XCTAssertEqual(
            try decode("[1, 2, 0, 1, 0, 0, 1, true]"),
            PathPoint.curve(1, 2, 0, color: .red)
        )
    }

    func testDecodingCurvedPathPoint2DWithTranslucentColor() {
        XCTAssertEqual(
            try decode("[1, 2, 0, 1, 0, 0, 0.5, true]"),
            PathPoint.curve(1, 2, color: .red.withAlphaComponent(0.5))
        )
    }

    func testEncodingCurvedPathPoint2DWithTexcoord() throws {
        let encoded = try encode(PathPoint.curve(1, 2, texcoord: [3, 4]))
        XCTAssertEqual(encoded, "[1,2,3,4,true]")
    }

    func testEncodingCurvedPathPoint2DWithTexcoord3D() throws {
        let encoded = try encode(PathPoint.curve(1, 2, texcoord: [3, 4, 5]))
        XCTAssertEqual(encoded, "[1,2,0,3,4,5,true]")
    }

    func testEncodingCurvedPathPoint2DWithOpaqueColor() throws {
        let encoded = try encode(PathPoint.curve(1, 2, color: .red))
        XCTAssertEqual(encoded, "[1,2,0,1,0,0,1,true]")
    }

    func testDecodingCurvedPathPoint3DWithTexcoord() {
        XCTAssertEqual(
            try decode("[1, 2, 3, 4, 5, true]"),
            PathPoint.curve(1, 2, 3, texcoord: [4, 5])
        )
    }

    func testDecodingCurvedPathPoint3DWithTexcoord3D() {
        XCTAssertEqual(
            try decode("[1, 2, 3, 4, 5, 6, true]"),
            PathPoint.curve(1, 2, 3, texcoord: [4, 5, 6])
        )
    }

    func testDecodingCurvedPathPoint3DWithTexcoord3DAndOpaqueColor() {
        XCTAssertEqual(
            try decode("[1, 2, 3, 4, 5, 6, 1, 0, 0, true]"),
            PathPoint.curve(1, 2, 3, texcoord: [4, 5, 6], color: .red)
        )
    }

    func testDecodingCurvedPathPoint3DWithTexcoord3DAndTranslucentColor() {
        XCTAssertEqual(
            try decode("[1, 2, 3, 4, 5, 6, 1, 0, 0, 0.5, true]"),
            PathPoint.curve(1, 2, 3, texcoord: [4, 5, 6], color: .red.withAlphaComponent(0.5))
        )
    }

    func testEncodingCurvedPathPoint3DWithTexcoord() throws {
        let encoded = try encode(PathPoint.curve(1, 2, 3, texcoord: [4, 5]))
        XCTAssertEqual(encoded, "[1,2,3,4,5,true]")
    }

    func testEncodingCurvedPathPoint3DWithTexcoordAndOpaqueColor() throws {
        let encoded = try encode(PathPoint.curve(1, 2, 3, texcoord: [4, 5], color: .red))
        XCTAssertEqual(encoded, "[1,2,3,4,5,0,1,0,0,true]")
    }

    func testEncodingCurvedPathPoint3DWithTexcoordAndTranslucentColor() throws {
        let encoded = try encode(PathPoint.curve(
            Vector(1, 2, 3),
            texcoord: Vector(4, 5),
            color: .red.withAlphaComponent(0.5)
        ))
        XCTAssertEqual(encoded, "[1,2,3,4,5,0,1,0,0,0.5,true]")
    }

    func testEncodingCurvedPathPoint3DWithTexcoord3D() throws {
        let encoded = try encode(PathPoint.curve(1, 2, 3, texcoord: [4, 5, 6]))
        XCTAssertEqual(encoded, "[1,2,3,4,5,6,true]")
    }

    func testEncodingCurvedPathPoint3DWithTexcoord3DAndOpaqueColor() throws {
        let encoded = try encode(PathPoint.curve(1, 2, 3, texcoord: [4, 5, 6], color: .red))
        XCTAssertEqual(encoded, "[1,2,3,4,5,6,1,0,0,true]")
    }

    func testEncodingCurvedPathPoint3DWithTexcoord3DAndTranslucentColor() throws {
        let encoded = try encode(PathPoint.curve(1, 2, 3, texcoord: [4, 5, 6], color: .red.withAlphaComponent(0.5)))
        XCTAssertEqual(encoded, "[1,2,3,4,5,6,1,0,0,0.5,true]")
    }

    // MARK: Path

    func testDecodingSimplePath() {
        XCTAssertEqual(try decode("[[1, 2, 3], [2, 0]]"), Path([.point(1, 2, 3), .point(2, 0)]))
    }

    func testDecodingKeyedPath() {
        XCTAssertEqual(try decode("""
        { "points": [[1, 2, 3], [2, 0]] }
        """), Path([.point(1, 2, 3), .point(2, 0)]))
    }

    func testDecodingSubpath() {
        XCTAssertEqual(try decode("""
        {
            "subpaths": [
                [[1, 2, 3], [2, 0]]
            ]
        }
        """), Path(subpaths: [Path([.point(1, 2, 3), .point(2, 0)])]))
    }

    func testPathWindingRuleRoundTrip() throws {
        let path = Path(subpaths: [.square(size: 4), .square(size: 2)], windingRule: .nonZero)
        let single = Path.square().withWindingRule(.evenOdd)

        XCTAssertEqual(try decode(encode(path)), path)
        XCTAssertEqual(try decode(encode(single)), single)
        XCTAssertEqual(try encode(Path.square()).first, "[")
        let empty: Path = try decode("{\"subpaths\": [], \"windingRule\": \"nonZero\"}")
        XCTAssertEqual(empty, .empty)
        XCTAssertEqual(try encode(empty), "[]")
    }

    // MARK: Rotation

    func testDecodingIdentityRotation() {
        XCTAssertEqual(try decode("[]"), Rotation.identity)
        XCTAssertEqual(try decode("{}"), Rotation.identity)
    }

    func testEncodingIdentityRotation() {
        XCTAssertEqual(try encode(Rotation.identity), "[]")
    }

    func testDecodingRollRotation() {
        XCTAssertEqual(try decode("[1]"), Rotation(roll: .radians(1)))
        XCTAssertEqual(try decode("""
        { "radians": 1 }
        """), Rotation(roll: .radians(1)))
    }

    func testDecodingPitchYawRollRotation() {
        XCTAssertEqual(
            try decode("[1, 2, 3]"),
            Rotation(pitch: .radians(1), yaw: .radians(2), roll: .radians(3))
        )
    }

    func testDecodingAxisAngleRotation() {
        XCTAssertEqual(try decode("[0, 0, -1, 1]"), Rotation(roll: .radians(-1)))
        XCTAssertEqual(try decode("""
        { "axis": [0, 0, -1], "radians": 1 }
        """), Rotation(roll: .radians(-1)))
    }

    func testEncodingAndDecodingRotation() throws {
        let rotation = try XCTUnwrap(Rotation(axis: .unitX, angle: .radians(2)))
        let encoded = try encode(rotation)
        XCTAssertEqual(rotation, try decode(encoded))
    }

    func testEncodingAndDecodingPitchYawRollRotation() throws {
        let rotation = Rotation(pitch: .degrees(10), yaw: .degrees(20), roll: .degrees(30))
        let encoded = try encode(rotation)
        XCTAssertEqual(rotation, try decode(encoded))
    }
}
