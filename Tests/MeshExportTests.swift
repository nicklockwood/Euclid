//
//  MeshExportTests.swift
//  EuclidTests
//
//  Created by Nick Lockwood on 22/08/2023.
//  Copyright © 2023 Nick Lockwood. All rights reserved.
//

@testable import Euclid
import XCTest

final class MeshExportTests: XCTestCase {
    func testTextExportsPreserveDistantVertices() throws {
        let mesh = Mesh.cube().translated(by: [1_000_000, -1_000_000, 0.123456789])
        for copy in try [
            XCTUnwrap(Mesh(objString: mesh.objString())),
            XCTUnwrap(Mesh(offString: mesh.offString())),
            XCTUnwrap(Mesh(stlString: mesh.stlString())),
            XCTUnwrap(Mesh(plyString: mesh.plyString())),
        ] {
            XCTAssertEqual(copy.bounds, mesh.bounds)
            XCTAssertTrue(copy.isWatertight)
        }
    }

    func testInvalidExportLeavesModelAndSidecarsUntouched() throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let staging = directory.appendingPathComponent("staging")
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: directory) }
        let model = directory.appendingPathComponent("mesh.obj")
        let library = directory.appendingPathComponent("mesh.mtl")
        let staged = staging.appendingPathComponent("mesh.obj")
        try Data("original".utf8).write(to: model)
        try Data("original".utf8).write(to: library)
        try Data("updated".utf8).write(to: staging.appendingPathComponent("mesh.mtl"))
        try Data().write(to: staged)
        XCTAssertThrowsError(try publishMesh(staged, to: model, isCancelled: { false }))
        try Data("updated".utf8).write(to: staged)
        XCTAssertThrowsError(try publishMesh(staged, to: model) {
            (try? Data(contentsOf: library)) == Data("updated".utf8)
        }) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(try Data(contentsOf: model), Data("original".utf8))
        XCTAssertEqual(try Data(contentsOf: library), Data("original".utf8))
    }

    func testExportReplacesExistingModelAndSidecars() throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let staging = directory.appendingPathComponent("staging")
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: directory) }
        for name in ["mesh.obj", "mesh.mtl"] {
            try Data("original".utf8).write(to: directory.appendingPathComponent(name))
            try Data(name.utf8).write(to: staging.appendingPathComponent(name))
        }
        try publishMesh(
            staging.appendingPathComponent("mesh.obj"),
            to: directory.appendingPathComponent("mesh.obj"),
            isCancelled: { false }
        )
        for name in ["mesh.obj", "mesh.mtl"] {
            XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent(name)), Data(name.utf8))
        }
    }

    func testCancelledFileExportPreservesDestination() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let mesh = Mesh.sphere(slices: 128)
        var formats = ["stl", "stla", "off", "ply", "obj"]
        #if canImport(SceneKit) && !os(watchOS)
        formats.append("scn")
        #endif
        for ext in formats {
            let url = directory.appendingPathComponent("mesh.\(ext)")
            let original = Data("existing file".utf8)
            try original.write(to: url)
            let counter = IOCancellationCounter(limit: 20)
            XCTAssertThrowsError(try mesh.write(to: url, isCancelled: { counter.poll() })) {
                XCTAssertTrue($0 is CancellationError, "\(ext): \($0)")
            }
            XCTAssertEqual(try Data(contentsOf: url), original, ext)
        }
    }

    func testCancellableNativeWritersPreserveOutput() throws {
        let mesh = Mesh.cube()
        XCTAssertEqual(try mesh.stlData(isCancelled: { false }), mesh.stlData())
        XCTAssertEqual(try mesh.stlString(isCancelled: { false }), mesh.stlString())
        XCTAssertEqual(try mesh.offString(isCancelled: { false }), mesh.offString())
        XCTAssertEqual(try mesh.objString(isCancelled: { false }), mesh.objString())
        for ext in ["stl", "stla", "off", "ply"] {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).\(ext)")
            defer { try? FileManager.default.removeItem(at: url) }
            try mesh.write(to: url, isCancelled: { false })
            XCTAssertFalse(try Mesh(url: url, isCancelled: { false }).polygons.isEmpty)
        }
    }

    // MARK: STL export

    func testCubeSTL() {
        let cube = Mesh.cube().translated(by: [0.5, 0.5, 0.5])
        let stl = cube.stlString(options: .init(name: "Foo", indent: " "))
        XCTAssertEqual(stl, """
        solid Foo
        facet normal 1 0 0
         outer loop
          vertex 1 0 1
          vertex 1 0 0
          vertex 1 1 0
         endloop
        endfacet
        facet normal 1 0 0
         outer loop
          vertex 1 0 1
          vertex 1 1 0
          vertex 1 1 1
         endloop
        endfacet
        facet normal -1 0 0
         outer loop
          vertex 0 0 0
          vertex 0 0 1
          vertex 0 1 1
         endloop
        endfacet
        facet normal -1 0 0
         outer loop
          vertex 0 0 0
          vertex 0 1 1
          vertex 0 1 0
         endloop
        endfacet
        facet normal 0 1 0
         outer loop
          vertex 0 1 1
          vertex 1 1 1
          vertex 1 1 0
         endloop
        endfacet
        facet normal 0 1 0
         outer loop
          vertex 0 1 1
          vertex 1 1 0
          vertex 0 1 0
         endloop
        endfacet
        facet normal 0 -1 0
         outer loop
          vertex 0 0 0
          vertex 1 0 0
          vertex 1 0 1
         endloop
        endfacet
        facet normal 0 -1 0
         outer loop
          vertex 0 0 0
          vertex 1 0 1
          vertex 0 0 1
         endloop
        endfacet
        facet normal 0 0 1
         outer loop
          vertex 0 0 1
          vertex 1 0 1
          vertex 1 1 1
         endloop
        endfacet
        facet normal 0 0 1
         outer loop
          vertex 0 0 1
          vertex 1 1 1
          vertex 0 1 1
         endloop
        endfacet
        facet normal 0 0 -1
         outer loop
          vertex 1 0 0
          vertex 0 0 0
          vertex 0 1 0
         endloop
        endfacet
        facet normal 0 0 -1
         outer loop
          vertex 1 0 0
          vertex 0 1 0
          vertex 1 1 0
         endloop
        endfacet
        endsolid Foo
        """)
    }

    func testCubeSTLData() {
        let cube = Mesh.cube().translated(by: [0.5, 0.5, 0.5])
        let stlData = cube.stlData()
        XCTAssertEqual(stlData.count, 80 + 4 + 12 * 50)
        let hex = stlData.reduce(into: "") { $0 += String(format: "%02x", $1) }
        XCTAssertEqual(hex, """
        000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000\
        00000000000000000000000000000000000000000000000000c0000000000803f00000000000000000000803f000000000000803f000080\
        3f00000000000000000000803f0000803f0000000000000000803f00000000000000000000803f000000000000803f0000803f0000803f0\
        00000000000803f0000803f0000803f0000000080bf000000800000008000000000000000000000000000000000000000000000803f0000\
        00000000803f0000803f0000000080bf0000008000000080000000000000000000000000000000000000803f0000803f000000000000803\
        f000000000000000000000000803f00000000000000000000803f0000803f0000803f0000803f0000803f0000803f0000803f0000000000\
        00000000000000803f00000000000000000000803f0000803f0000803f0000803f00000000000000000000803f000000000000000000800\
        00080bf000000800000000000000000000000000000803f00000000000000000000803f000000000000803f000000000080000080bf0000\
        00800000000000000000000000000000803f000000000000803f00000000000000000000803f000000000000000000000000803f0000000\
        0000000000000803f0000803f000000000000803f0000803f0000803f0000803f000000000000000000000000803f000000000000000000\
        00803f0000803f0000803f0000803f000000000000803f0000803f00000000008000000080000080bf0000803f000000000000000000000\
        0000000000000000000000000000000803f0000000000000000008000000080000080bf0000803f0000000000000000000000000000803f\
        000000000000803f0000803f000000000000
        """)
    }

    func testRedCubeSTLData() {
        let cube = Mesh.cube(material: Color.red).translated(by: [0.5, 0.5, 0.5])
        let stlData = cube.stlData()
        XCTAssertEqual(stlData.count, 80 + 4 + 12 * 50)
        let hex = stlData.reduce(into: "") { $0 += String(format: "%02x", $1) }
        XCTAssertEqual(hex, """
        000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000\
        00000000000000000000000000000000000000000000000000c0000000000803f00000000000000000000803f000000000000803f000080\
        3f00000000000000000000803f0000803f0000000000fc0000803f00000000000000000000803f000000000000803f0000803f0000803f0\
        00000000000803f0000803f0000803f00fc000080bf000000800000008000000000000000000000000000000000000000000000803f0000\
        00000000803f0000803f00fc000080bf0000008000000080000000000000000000000000000000000000803f0000803f000000000000803\
        f0000000000fc000000000000803f00000000000000000000803f0000803f0000803f0000803f0000803f0000803f0000803f0000000000\
        fc000000000000803f00000000000000000000803f0000803f0000803f0000803f00000000000000000000803f0000000000fc000000800\
        00080bf000000800000000000000000000000000000803f00000000000000000000803f000000000000803f00fc00000080000080bf0000\
        00800000000000000000000000000000803f000000000000803f00000000000000000000803f00fc00000000000000000000803f0000000\
        0000000000000803f0000803f000000000000803f0000803f0000803f0000803f00fc00000000000000000000803f000000000000000000\
        00803f0000803f0000803f0000803f000000000000803f0000803f00fc0000008000000080000080bf0000803f000000000000000000000\
        0000000000000000000000000000000803f0000000000fc0000008000000080000080bf0000803f0000000000000000000000000000803f\
        000000000000803f0000803f0000000000fc
        """)
    }

    func testSTLColorsClampExtendedSRGBComponents() {
        let color = Color(red: 1.5, green: -0.5, blue: 0.5)
        let data = Mesh.cube(material: color).stlData()
        let attribute = UInt16(data[132]) | UInt16(data[133]) << 8
        XCTAssertEqual(attribute, 0x8000 | (31 << 10) | 16)
    }

    func testSTLColorsPreserveEncodedComponents() throws {
        let color = Color(red: 0.5, green: 0.25, blue: 0.75)
        let data = Mesh.cube(material: color).stlData()
        let expected: UInt16 = 0x8000 | (16 << 10) | (8 << 5) | 23
        let attribute = UInt16(data[132]) | UInt16(data[133]) << 8
        XCTAssertEqual(attribute, expected)
        let imported = try XCTUnwrap(Mesh(stlData: data))
        let decoded = try XCTUnwrap(imported.polygons.first?.material as? Color)
        XCTAssertEqual(decoded, Color(red: 16.0 / 31, green: 8.0 / 31, blue: 23.0 / 31))
        #if canImport(AppKit) || canImport(UIKit)
        let platform = OSColor(red: 0.5, green: 0.25, blue: 0.75, alpha: 1)
        XCTAssertEqual(Mesh.cube(material: platform).stlData(), data)
        #endif
    }

    func testCubeSTLDataWithCustomHeader() throws {
        let cube = Mesh.cube().translated(by: Vector(0.5, 0.5, 0.5))
        let header = try XCTUnwrap("Hello World".data(using: .utf8))
        let stlData = cube.stlData(options: .init(header: header))
        XCTAssertEqual(stlData.count, 80 + 4 + 12 * 50)
        XCTAssertEqual(stlData.prefix(header.count), header)
        let hex = stlData.reduce(into: "") { $0 += String(format: "%02x", $1) }
        XCTAssertEqual(hex, """
        48656c6c6f20576f726c6400000000000000000000000000000000000000000000000000000000000000000000000000000000000000000\
        00000000000000000000000000000000000000000000000000c0000000000803f00000000000000000000803f000000000000803f000080\
        3f00000000000000000000803f0000803f0000000000000000803f00000000000000000000803f000000000000803f0000803f0000803f0\
        00000000000803f0000803f0000803f0000000080bf000000800000008000000000000000000000000000000000000000000000803f0000\
        00000000803f0000803f0000000080bf0000008000000080000000000000000000000000000000000000803f0000803f000000000000803\
        f000000000000000000000000803f00000000000000000000803f0000803f0000803f0000803f0000803f0000803f0000803f0000000000\
        00000000000000803f00000000000000000000803f0000803f0000803f0000803f00000000000000000000803f000000000000000000800\
        00080bf000000800000000000000000000000000000803f00000000000000000000803f000000000000803f000000000080000080bf0000\
        00800000000000000000000000000000803f000000000000803f00000000000000000000803f000000000000000000000000803f0000000\
        0000000000000803f0000803f000000000000803f0000803f0000803f0000803f000000000000000000000000803f000000000000000000\
        00803f0000803f0000803f0000803f000000000000803f0000803f00000000008000000080000080bf0000803f000000000000000000000\
        0000000000000000000000000000000803f0000000000000000008000000080000080bf0000803f0000000000000000000000000000803f\
        000000000000803f0000803f000000000000
        """)
    }

    // MARK: OBJ export

    func testCubeOBJ() {
        let cube = Mesh.cube().translated(by: [0.5, 0.5, 0.5])
        let obj = cube.objString()
        XCTAssertEqual(obj, """
        v 1 0 1
        v 1 0 0
        v 1 1 0
        v 1 1 1
        v 0 0 0
        v 0 0 1
        v 0 1 1
        v 0 1 0

        vt 0 1
        vt 1 1
        vt 1 0
        vt 0 0

        f 1/1 2/2 3/3 4/4
        f 5/1 6/2 7/3 8/4
        f 7/1 4/2 3/3 8/4
        f 5/1 2/2 1/3 6/4
        f 6/1 1/2 4/3 7/4
        f 2/1 5/2 8/3 3/4
        """)
    }

    func testOBJPreservesTextureAndColorPrecision() throws {
        let uv = Vector(0.123456789, 1, 0.987654321)
        let color = Color(red: 0.876543219, green: 0, blue: 1)
        let mesh = try Mesh([XCTUnwrap(Polygon([
            Vertex(.zero, texcoord: uv, color: color),
            Vertex(.unitX),
            Vertex(.unitY),
        ]))])
        let obj = mesh.objString()
        XCTAssertTrue(obj.contains("vt 0.123456789 1 0.987654321\n"))
        let copy = try XCTUnwrap(Mesh(objString: obj))
        let vertex = try XCTUnwrap(copy.polygons.first?.vertices.first { $0.position == .zero })
        XCTAssertEqual(vertex.texcoord, uv)
        XCTAssertEqual(vertex.color, color)
    }

    func testCylinderOBJ() {
        let cylinder = Mesh.cylinder(slices: 4)
        let obj = cylinder.objString()
        XCTAssertEqual(obj, """
        v 0 0.5 0
        v -0.5 0.5 0
        v 0 0.5 0.5
        v -0.5 -0.5 0
        v 0 -0.5 0.5
        v 0 -0.5 0
        v 0.5 0.5 0
        v 0.5 -0.5 0
        v 0 0.5 -0.5
        v 0 -0.5 -0.5

        vt 0.125 0
        vt 0 0
        vt 0.25 0
        vt 0 1
        vt 0.25 1
        vt 0.125 1
        vt 0.375 0
        vt 0.5 0
        vt 0.5 1
        vt 0.375 1
        vt 0.625 0
        vt 0.75 0
        vt 0.75 1
        vt 0.625 1
        vt 0.875 0
        vt 1 0
        vt 1 1
        vt 0.875 1

        vn 0 1 0
        vn -6.123233995736766e-17 0 1
        vn -1 0 0
        vn 0 -1 0
        vn 1 0 1.2246467991473532e-16
        vn 1.8369701987210297e-16 0 -1
        vn -1 0 -2.4492935982947064e-16

        f 1/1/1 2/2/1 3/3/1
        f 3/3/2 2/2/3 4/4/3 5/5/2
        f 5/5/4 4/4/4 6/6/4
        f 1/7/1 3/3/1 7/8/1
        f 7/8/5 3/3/2 5/5/2 8/9/5
        f 8/9/4 5/5/4 6/10/4
        f 1/11/1 7/8/1 9/12/1
        f 9/12/6 7/8/5 8/9/5 10/13/6
        f 10/13/4 8/9/4 6/14/4
        f 1/15/1 9/12/1 2/16/1
        f 2/16/7 9/12/6 10/13/6 4/17/7
        f 4/17/4 10/13/4 6/18/4
        """)
    }

    func testGradientLatheOBJ() {
        let cylinder = Mesh.lathe(Path([
            .point(0, 1, color: .red),
            .point(1, 0, color: .green),
            .point(0, -1, color: .blue),
        ]), slices: 4)
        let obj = cylinder.objString()
        XCTAssertEqual(obj, """
        v 0 1 0 1 0 0
        v -1 0 0 0 1 0
        v 0 0 1 0 1 0
        v 0 -1 0 0 0 1
        v 1 0 0 0 1 0
        v 0 0 -1 0 1 0

        vt 0.125 0
        vt 0 0.5
        vt 0.25 0.5
        vt 0.125 1
        vt 0.375 0
        vt 0.5 0.5
        vt 0.375 1
        vt 0.625 0
        vt 0.75 0.5
        vt 0.625 1
        vt 0.875 0
        vt 1 0.5
        vt 0.875 1

        vn -0.7071067811865475 0.7071067811865475 0
        vn -4.329780281177466e-17 0.7071067811865475 0.7071067811865475
        vn -4.329780281177466e-17 -0.7071067811865475 0.7071067811865475
        vn -0.7071067811865475 -0.7071067811865475 0
        vn 0.7071067811865475 0.7071067811865475 8.659560562354932e-17
        vn 0.7071067811865475 -0.7071067811865475 8.659560562354932e-17
        vn 1.2989340843532398e-16 0.7071067811865475 -0.7071067811865475
        vn 1.2989340843532398e-16 -0.7071067811865475 -0.7071067811865475
        vn -0.7071067811865475 0.7071067811865475 -1.7319121124709863e-16
        vn -0.7071067811865475 -0.7071067811865475 -1.7319121124709863e-16

        f 1/1/1 2/2/1 3/3/2
        f 3/3/3 2/2/4 4/4/4
        f 1/5/2 3/3/2 5/6/5
        f 5/6/6 3/3/3 4/7/3
        f 1/8/5 5/6/5 6/9/7
        f 6/9/8 5/6/6 4/10/6
        f 1/11/7 6/9/7 2/12/9
        f 2/12/10 6/9/8 4/13/8
        """)
    }

    // MARK: OFF export

    func testCubeOFF() {
        let cube = Mesh.cube().translated(by: [0.5, 0.5, 0.5])
        let off = cube.offString()
        XCTAssertEqual(off, """
        OFF
        8 6 0
        1 0 1
        1 0 0
        1 1 0
        1 1 1
        0 0 0
        0 0 1
        0 1 1
        0 1 0
        4 0 1 2 3
        4 4 5 6 7
        4 6 3 2 7
        4 4 1 0 5
        4 5 0 3 6
        4 1 4 7 2
        """)
    }
}

private final class IOCancellationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private let limit: Int

    init(limit: Int) { self.limit = limit }

    func poll() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return count >= limit
    }
}
