//
//  MeshLoftTests.swift
//  Euclid
//
//  Created by Nick Lockwood on 17/06/2025.
//  Copyright © 2025 Nick Lockwood. All rights reserved.
//

@testable import Euclid
import XCTest

final class MeshLoftTests: XCTestCase {
    func testLoftAveragesWallNormalsUnlessContourIsRepeated() {
        let bottom = Path.square(size: 2)
        let middle = bottom.translated(by: .unitZ)
        let top = Path.square().translated(by: .unitZ * 2)

        for (sections, isSharp) in [([bottom, middle, top], false), ([bottom, middle, middle, top], true)] {
            for contours in [sections, Array(sections.reversed())] {
                let mesh = Mesh.loft(contours)
                XCTAssertTrue(mesh.isWatertight)
                let sides = mesh.polygons.filter { abs($0.plane.normal.z) < 1 - epsilon }
                XCTAssertEqual(sides.count, 8)
                for side in sides {
                    let seam = side.vertices.filter { $0.position.z == 1 }
                    XCTAssertEqual(seam.count, 2)
                    let straight = Vector(side.plane.normal.x, side.plane.normal.y).normalized()
                    let sloped = (straight + .unitZ * 0.5).normalized()
                    let expected = isSharp ? side.plane.normal : (straight + sloped).normalized()
                    for vertex in seam {
                        XCTAssertEqual(vertex.normal, expected, accuracy: epsilon)
                    }
                }
            }
        }
    }

    func testLoftPreservesSmoothingAroundCurvedContours() {
        let outer = Path.circle(radius: 1, segments: 8)
        let inner = Path.circle(radius: 0.25, segments: 8)
        for (bottom, top) in [
            (outer, outer.scaled(by: 0.5)),
            (Path(subpaths: [outer, inner]), Path(subpaths: [outer, inner]).scaled(by: 0.5)),
            (Path(subpaths: [outer, inner]), Path(subpaths: [outer.scaled(by: 0.5), inner])),
        ] {
            let middle = bottom.translated(by: .unitZ)
            let top = top.translated(by: .unitZ * 2)
            let mesh = Mesh.loft([bottom, middle, middle, top])
            let smooth = Mesh.loft([bottom, middle, top])
            XCTAssertEqual(mesh.polygons.map(\.orderedEdges), smooth.polygons.map(\.orderedEdges))
            for (loft, isSharp) in [(mesh, true), (smooth, false)] {
                var seamVertexCount = 0
                for side in loft.polygons where abs(side.plane.normal.z) < 1 - epsilon {
                    for vertex in side.vertices where vertex.position.z == 1 {
                        let radial = Vector(vertex.position.x, vertex.position.y)
                        guard radial.length > 0.75 else { continue }
                        let sloped = (radial + .unitZ * 0.5).normalized()
                        let expected = isSharp ? (side.bounds.max.z == 2 ? sloped : radial) :
                            (radial + sloped).normalized()
                        XCTAssertEqual(vertex.normal, expected, accuracy: epsilon)
                        seamVertexCount += 1
                    }
                }
                XCTAssertEqual(seamVertexCount, 32)
            }
        }
    }

    func testTwistedLoftHoleWindingDoesNotChangeVolume() {
        /// A square from (a, a) to (b, b), counter-clockwise.
        func square(_ a: Double, _ b: Double) -> [(Double, Double)] { [(a, a), (b, a), (b, b), (a, b)] }

        /// Rings scaled and turned about the origin from bottom to top, lofted.
        func loft(
            _ contours: [[(Double, Double)]],
            sections: Int,
            depth: Double,
            twist: Double,
            taper: Double
        ) -> Mesh {
            let rings = (0 ... sections).map { s -> Path in
                let along = Double(s) / Double(sections)
                let scale = 1 + (taper - 1) * along
                let angle = twist * along * .pi / 180
                let paths = contours.map { contour -> Path in
                    let points = contour.map { u, v -> PathPoint in
                        let (x, y) = (u * scale, v * scale)
                        return .point(Vector(
                            x * cos(angle) - y * sin(angle),
                            x * sin(angle) + y * cos(angle),
                            depth * along
                        ))
                    }
                    return Path(points + [points[0]])
                }
                return paths.count == 1 ? paths[0] : Path(subpaths: paths)
            }
            return Mesh.loft(rings)
        }

        let outer = square(-10, 10), hole = square(2, 6)
        for twist in [-45.0, 0, 45] {
            for depth in [-10.0, 10] {
                let solid = loft([outer], sections: 19, depth: depth, twist: twist, taper: 0.5)
                for contours in [
                    [outer, hole],
                    [outer, hole.reversed()],
                    [outer.reversed(), hole],
                    [outer.reversed(), hole.reversed()],
                ] {
                    let mesh = loft(contours, sections: 19, depth: depth, twist: twist, taper: 0.5)
                    XCTAssertEqual(mesh.signedVolume, solid.signedVolume * 0.96, accuracy: 1e-8)
                    XCTAssertTrue(mesh.makeWatertight().isWatertight)
                }
            }
        }
    }

    func testLoftCoplanarFaces() {
        let shapes = [
            Path.square(),
            Path.square().translated(by: [1.0, 1.0, 0.0]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssertTrue(loft.isWatertight)
        XCTAssertEqual(loft.watertightIfSet, true)
        XCTAssertTrue(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 6)
        XCTAssertEqual(loft.signedVolume, 0)
        for polygon in loft.polygons {
            for vertex in polygon.vertices {
                XCTAssertEqual(vertex.normal, polygon.plane.normal, accuracy: epsilon)
            }
        }
        XCTAssertFalse(loft.isKnownConvex)
        XCTAssertTrue(loft.isActuallyConvex)

        let loft2 = Mesh.loft(shapes, faces: .front)
        XCTAssertTrue(loft2.isWatertight)
        XCTAssertEqual(loft2.watertightIfSet, true)
        XCTAssertTrue(loft2.polygons.areWatertight)
        XCTAssertEqual(loft2.polygons.count, loft.polygons.count)
        XCTAssertEqual(loft2.signedVolume, loft.signedVolume)
        XCTAssertFalse(loft2.isKnownConvex)
        XCTAssertTrue(loft2.isActuallyConvex)

        // Every vertex in the loft should be contained by one of our shapes
        let vertices = loft.polygons.flatMap(\.vertices)
        XCTAssert(vertices.allSatisfy { vertex in
            shapes.contains(where: {
                $0.points.contains(where: { $0.position == vertex.position })
            })
        })
    }

    func testLoftOverlappingCoplanarFaces() {
        let shapes = [
            Path.square(),
            Path.square().translated(by: [0.5, 0.5, 0.0]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssertTrue(loft.isWatertight)
        XCTAssertEqual(loft.watertightIfSet, true)
        XCTAssertTrue(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 6)
        XCTAssertEqual(loft.signedVolume, 0)
        XCTAssertFalse(loft.isKnownConvex)
        XCTAssertTrue(loft.isActuallyConvex)

        let loft2 = Mesh.loft(shapes, faces: .front)
        XCTAssertTrue(loft2.isWatertight)
        XCTAssertEqual(loft2.watertightIfSet, true)
        XCTAssertTrue(loft2.polygons.areWatertight)
        XCTAssertEqual(loft2.polygons.count, loft.polygons.count)
        XCTAssertEqual(loft2.signedVolume, loft.signedVolume)
        XCTAssertFalse(loft2.isKnownConvex)
        XCTAssertTrue(loft2.isActuallyConvex)

        // Every vertex in the loft should be contained by one of our shapes
        let vertices = loft.polygons.flatMap(\.vertices)
        XCTAssert(vertices.allSatisfy { vertex in
            shapes.contains(where: {
                $0.points.contains(where: { $0.position == vertex.position })
            })
        })
    }

    func testLoftAdjacentCoplanarFaces() {
        let shapes = [
            Path.square(),
            Path.square().translated(by: [0.0, 1.0, 0.0]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssertTrue(loft.isWatertight)
        XCTAssertEqual(loft.watertightIfSet, true)
        XCTAssertTrue(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 4)
        XCTAssertEqual(loft.signedVolume, 0)
        XCTAssertFalse(loft.isKnownConvex)
        XCTAssertTrue(loft.isActuallyConvex)

        let loft2 = Mesh.loft(shapes, faces: .front)
        XCTAssertTrue(loft2.isWatertight)
        XCTAssertEqual(loft2.watertightIfSet, true)
        XCTAssertTrue(loft2.polygons.areWatertight)
        XCTAssertEqual(loft2.polygons.count, loft.polygons.count)
        XCTAssertEqual(loft2.signedVolume, loft.signedVolume)
        XCTAssertFalse(loft2.isKnownConvex)
        XCTAssertTrue(loft2.isActuallyConvex)

        // Every vertex in the loft should be contained by one of our shapes
        let vertices = loft.polygons.flatMap(\.vertices)
        XCTAssert(vertices.allSatisfy { vertex in
            shapes.contains(where: {
                $0.points.contains(where: { $0.position == vertex.position })
            })
        })
    }

    func testLoftOrthogonalFaces() {
        let shapes = [
            Path.square(),
            Path([
                .point(-2.0, 1.0, 1.0),
                .point(-2.0, 1.0, -1.0),
                .point(2.0, 1.0, -1.0),
                .point(2.0, 1.0, 1.0),
                .point(-2.0, 1.0, 1.0),
            ]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssertTrue(loft.isWatertight) // TODO: not sure this is right?
        XCTAssertEqual(loft.watertightIfSet, true)
        XCTAssertTrue(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 10)
        XCTAssertGreaterThan(loft.signedVolume, 0)
        XCTAssertFalse(loft.isKnownConvex)
        XCTAssertFalse(loft.isActuallyConvex)

        let loft2 = Mesh.loft(shapes, faces: .front)
        XCTAssertTrue(loft2.isWatertight) // TODO: not sure this is right?
        XCTAssertEqual(loft2.watertightIfSet, true)
        XCTAssertTrue(loft2.polygons.areWatertight)
        XCTAssertEqual(loft2.polygons.count, loft.polygons.count)
        XCTAssertEqual(loft2.signedVolume, loft.signedVolume)
        XCTAssertFalse(loft2.isKnownConvex)
        XCTAssertFalse(loft2.isActuallyConvex)

        XCTAssert(loft.polygons.allSatisfy { polygon in
            polygon.vertices.allSatisfy(polygon.plane.intersects)
        })

        // Every vertex in the loft should be contained by one of our shapes
        let vertices = loft.polygons.flatMap(\.vertices)
        XCTAssert(vertices.allSatisfy { vertex in
            shapes.contains(where: {
                $0.points.contains(where: { $0.position == vertex.position })
            })
        })
    }

    func testLoftNonParallelFaces() {
        let shapes = [
            Path.circle().rotated(by: Rotation(yaw: .pi / 8)),
            Path.circle().rotated(by: Rotation(yaw: -.pi / 8))
                .translated(by: [0, 0, 1]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssertTrue(loft.isWatertight)
        XCTAssertTrue(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 18)
        XCTAssertGreaterThan(loft.signedVolume, 0)
        XCTAssertFalse(loft.isKnownConvex) // can't determine this yet
        XCTAssertTrue(loft.isActuallyConvex)

        let loft2 = Mesh.loft(shapes, faces: .front)
        XCTAssertTrue(loft2.isWatertight)
        XCTAssertTrue(loft2.polygons.areWatertight)
        XCTAssertEqual(loft2.polygons.count, loft.polygons.count)
        XCTAssertEqual(loft2.signedVolume, loft.signedVolume)
        XCTAssertFalse(loft2.isKnownConvex)
        XCTAssertTrue(loft2.isActuallyConvex)
    }

    func testLoftCoincidentClosedPaths() {
        let shapes = [
            Path.square(),
            Path.square(),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 2)
        XCTAssertEqual(loft.signedVolume, 0)
        XCTAssertTrue(loft.isKnownConvex)
        XCTAssertTrue(loft.isActuallyConvex)

        let loft2 = Mesh.loft(shapes, faces: .front)
        XCTAssertEqual(loft2.polygons.count, 1)
        XCTAssertFalse(loft2.isWatertight)
        XCTAssertFalse(loft2.polygons.areWatertight)
        XCTAssertEqual(loft2.polygons.count, 1)
        XCTAssertEqual(loft2.signedVolume, 0)
        XCTAssertTrue(loft2.isKnownConvex)
        XCTAssertTrue(loft2.isActuallyConvex)
    }

    func testLoftOffsetEdges() {
        let shapes = [
            Path.line(.zero, [0, 1]),
            Path.line([0, 0, 1], [0, 1, 1]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssertEqual(loft.polygons.count, 2)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.signedVolume, 0)
        XCTAssertFalse(loft.isKnownConvex) // can't determine this yet
        XCTAssertTrue(loft.isActuallyConvex)

        let loft2 = Mesh.loft(shapes, faces: .front)
        XCTAssertEqual(loft2.polygons.count, 1)
        XCTAssertFalse(loft2.isWatertight)
        XCTAssertFalse(loft2.polygons.areWatertight)
        XCTAssertEqual(loft2.signedVolume, 0)
        XCTAssertFalse(loft2.isKnownConvex)
        XCTAssertTrue(loft2.isActuallyConvex)
    }

    func testLoftCoincidentEdges() {
        let shapes = [
            Path.line([0, 0], [0, 1]),
            Path.line([0, 0], [0, 1]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssertEqual(loft, .empty)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.signedVolume, 0)
        XCTAssertTrue(loft.isKnownConvex)
        XCTAssertTrue(loft.isActuallyConvex)
    }

    func testLoftEmptyPathsArray() {
        let loft = Mesh.loft([])
        XCTAssertEqual(loft, .empty)
        XCTAssertEqual(loft.signedVolume, 0)
        XCTAssertTrue(loft.isKnownConvex)
        XCTAssertTrue(loft.isActuallyConvex)
    }

    func testLoftSinglePath() {
        let loft = Mesh.loft([.circle()])
        XCTAssertEqual(loft, .fill(.circle()))
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssert(loft.isKnownConvex)
        XCTAssert(loft.isActuallyConvex)
    }

    func testLoftCircleToSquare() {
        let shapes = [
            Path.circle(),
            Path.square().translated(by: [0, 0, 1]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 22)
        XCTAssertFalse(loft.isKnownConvex) // can't determine this yet
        XCTAssertTrue(loft.isActuallyConvex)
    }

    func testLoftSquareToCircle() {
        let shapes = [
            Path.square(),
            Path.circle().translated(by: [0, 0, 1]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 22)
        XCTAssertFalse(loft.isKnownConvex) // can't determine this yet
        XCTAssertTrue(loft.isActuallyConvex)
    }

    func testLoftCircleToStarWithMatchingEdgeCount() {
        let shapes = [
            Path.circle(segments: 10),
            Path.star(sides: 5).translated(by: [0, 0, 1]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertLessThanOrEqual(
            loft.polygons.flatMap(\.orderedEdges).map(\.length).max() ?? 0,
            1.3
        )
    }

    func testLoftBetweenDifferentPolygonVertexCounts() {
        for lowerSides in 3 ... 8 {
            for upperSides in 3 ... 12 where lowerSides != upperSides {
                let shapes = [
                    Path.polygon(radius: 0.5, sides: lowerSides),
                    Path.polygon(radius: 0.75, sides: upperSides)
                        .rotated(by: .roll(.pi / Double(upperSides)))
                        .translated(by: [0, 0, 1]),
                ]

                let loft = Mesh.loft(shapes)
                XCTAssertTrue(
                    loft.polygons.areWatertight,
                    "\(lowerSides)-sided to \(upperSides)-sided loft is not watertight"
                )
                XCTAssertTrue(
                    loft.isActuallyConvex,
                    "\(lowerSides)-sided to \(upperSides)-sided loft is not convex"
                )
            }
        }
    }

    func testLoftBetweenIrregularDifferentVertexCounts() {
        let angles = [0.0, 0.05, 0.1, 1.5, 3.0, 4.5]
        var points = angles.map {
            PathPoint.point(cos($0), sin($0), 1)
        }
        points.append(points[0])
        let shapes = [
            Path.square(),
            Path(points),
        ]

        for shapes in [shapes, shapes.reversed()] {
            let loft = Mesh.loft(shapes)
            XCTAssertTrue(loft.polygons.areWatertight)
            XCTAssertTrue(loft.isActuallyConvex)
        }
    }

    func testLoftOfUnevenCompoundProfilesPreservesSymmetry() throws {
        let lowerOutline = Path([
            .point(-4, -4), .point(4, -4), .point(4, -3), .point(4, -2), .point(4, -1),
            .point(4, 4), .point(2, 4), .point(2, 6), .point(-2, 6), .point(-2, 4),
            .point(-4, 4), .point(-4, -4),
        ])
        let upperOutline = Path([
            .point(-6, -6), .point(6, -6), .point(6, 6), .point(-6, 6),
            .point(-6, 3), .point(-6, 1), .point(-6, -6),
        ])
        let lowerHole = Path([
            .point(-3, -3), .point(3, -3), .point(3, 3), .point(1, 3), .point(1, 5),
            .point(-1, 5), .point(-1, 3), .point(-3, 3), .point(-3, -3),
        ])
        let lower = Path(subpaths: [lowerOutline, lowerHole.inverted()])
        let upper = Path(subpaths: [upperOutline, Path.square(size: 10).inverted()]).translated(by: [0, 0, 10])
        let midplane = try XCTUnwrap(Plane(normal: .unitZ, w: 5))
        for rotation in [Rotation.identity, .roll(.radians(0.3))] {
            let mesh = Mesh.loft([lower.rotated(by: rotation), upper.rotated(by: rotation)])
            XCTAssertTrue(mesh.polygons.areWatertight, "Loft rotated by \(rotation.angle)")

            let section = mesh.intersection(with: midplane).rotated(by: -rotation)
            XCTAssertEqual(section.subpaths.count, 2)
            let edges = section.subpaths.flatMap(\.orderedEdges)
            for point in section.points {
                let reflected = point.position.scaled(by: [-1, 1, 1])
                XCTAssertLessThan(edges.map { reflected.distance(from: $0) }.min() ?? .infinity, 1e-5)
            }
        }
    }

    func testLoftCircleToClosedPath() {
        let shapes = [
            Path.circle(),
            Path([
                .point(-1, -1, 1),
                .point(1, -1, 1),
                .point(1, 1, 1),
                .point(-1, -1, 1),
            ]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 21)
        XCTAssertGreaterThan(loft.signedVolume, 0)
        XCTAssertFalse(loft.isKnownConvex) // can't determine this yet
        XCTAssertTrue(loft.isActuallyConvex)

        let loft2 = Mesh.loft(shapes, faces: .front)
        XCTAssert(loft2.isWatertight)
        XCTAssert(loft2.polygons.areWatertight)
        XCTAssertEqual(loft2.polygons.count, loft.polygons.count)
        XCTAssertFalse(loft2.isKnownConvex) // can't determine this yet
        XCTAssertTrue(loft2.isActuallyConvex)
    }

    func testLoftCircleToOpenPath() {
        let shapes = [
            Path.circle(),
            Path([
                .point(-1, -1, 1),
                .point(1, -1, 1),
                .point(1, 1, 1),
                .point(-1, 1, 1),
            ]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 40)
        XCTAssertEqual(loft.signedVolume, 0)
        XCTAssertFalse(loft.isKnownConvex)
        XCTAssertFalse(loft.isActuallyConvex)

        let loft2 = Mesh.loft(shapes, faces: .front)
        XCTAssertFalse(loft2.isWatertight)
        XCTAssertFalse(loft2.polygons.areWatertight)
        XCTAssertEqual(loft2.polygons.count, 20)
        XCTAssertNotEqual(loft2.signedVolume, 0) // should be zero, but not reliable for non-watertight shape
        XCTAssertFalse(loft.isKnownConvex)
        XCTAssertFalse(loft.isActuallyConvex)
    }

    func testLoftClosedPathToCircle() {
        let shapes = [
            Path([
                .point(-1, -1),
                .point(1, -1),
                .point(1, 1),
                .point(-1, -1),
            ]),
            Path.circle().translated(by: [0, 0, 1]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 21)
        XCTAssertFalse(loft.isKnownConvex) // can't determine this yet
        XCTAssertTrue(loft.isActuallyConvex)
    }

    func testLoftOpenPathToCircle() {
        let shapes = [
            Path([
                .point(-1, -1),
                .point(1, -1),
                .point(1, 1),
                .point(-1, 1),
            ]),
            Path.circle().translated(by: [0, 0, 1]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 40)
        XCTAssertEqual(loft.signedVolume, 0)
        XCTAssertFalse(loft.isKnownConvex)
        XCTAssertFalse(loft.isActuallyConvex)

        let loft2 = Mesh.loft(shapes, faces: .front)
        XCTAssertFalse(loft2.isWatertight)
        XCTAssertFalse(loft2.polygons.areWatertight)
        XCTAssertEqual(loft2.polygons.count, 20)
        XCTAssertGreaterThan(loft2.signedVolume, 0) // should be zero, but not reliable for non-watertight shape
        XCTAssertFalse(loft2.isKnownConvex)
        XCTAssertFalse(loft2.isActuallyConvex)
    }

    func testLoftClosedToOpenToClosedPath() {
        let shapes = [
            Path.square(),
            Path([
                .point(-1, -1, 1),
                .point(1, -1, 1),
                .point(1, 1, 1),
                .point(-1, 1, 1),
            ]),
            Path.square().translated(by: [0, 0, 2]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 20)
    }

    func testLoftEmptyPathToPath() {
        let shapes = [
            Path.empty,
            Path.square(),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 2)
    }

    func testLoftPathToEmptyPath() {
        let shapes = [
            Path.square(),
            Path.empty,
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 2)
    }

    func testLoftSquareToLine() {
        let shapes = [
            Path.square(),
            Path([
                .point(0, 0.5, -1),
                .point(1, 0.5, -1),
                .point(0, 0.5, -1),
            ]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 6)
    }

    func testLoftLineToSquare() {
        let shapes = [
            Path([
                .point(0, 0.5, -1),
                .point(1, 0.5, -1),
                .point(0, 0.5, -1),
            ]),
            Path.square(),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 5)
        XCTAssertFalse(loft.isKnownConvex) // can't determine this yet
        XCTAssertTrue(loft.isActuallyConvex)
    }

    func testLoftPointToSquare() {
        let shapes = [
            Path([.point(0, 0, -1)]),
            Path.square(),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 5)
        XCTAssertFalse(loft.isKnownConvex) // can't determine this yet
        XCTAssertTrue(loft.isActuallyConvex)
    }

    func testLoftSquareToPoint() {
        let shapes = [
            Path.square(),
            Path([.point(0, 0, 1)]),
        ]

        let loft = Mesh.loft(shapes)
        XCTAssert(loft.isWatertight)
        XCTAssert(loft.polygons.areWatertight)
        XCTAssertEqual(loft.polygons.count, 5)
        XCTAssertFalse(loft.isKnownConvex) // can't determine this yet
        XCTAssertTrue(loft.isActuallyConvex)
    }

    func testLoftCompoundPathUsesEvenOddRule() {
        let outer = Path([
            .point(0, 0),
            .point(10, 0),
            .point(10, 10),
            .point(0, 10),
            .point(0, 0),
        ])
        let inner = Path([
            .point(2, 2),
            .point(8, 2),
            .point(8, 8),
            .point(2, 8),
            .point(2, 2),
        ])
        let compound = Path(subpaths: [outer, inner])
        let mesh = Mesh.loft([compound, compound.translated(by: .unitZ)])
        XCTAssertEqual(mesh.bounds, Bounds([0, 0, 0], [10, 10, 1]))
        XCTAssertEqual(mesh.polygons.surfaceArea, 192)
        XCTAssertTrue(mesh.isWatertight)
    }

    func testLoftDifferentSectionsUsesTheirExplicitWindingRule() {
        let first = Path(subpaths: [.square(size: 4), .square(size: 2)], windingRule: .nonZero)
        let last = Path(subpaths: [.square(size: 6), .square(size: 2.5)], windingRule: .nonZero)
            .translated(by: .unitZ)
        let mesh = Mesh.loft([first, last])

        XCTAssertTrue(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.signedVolume, (16 + 36 + 24) / 3.0, accuracy: epsilon)
    }

    func testLoftCompoundPathPropagatesCancellationDuringNormalization() {
        let first = Path.square(size: 2)
        let second = Path.square(size: 2).translated(by: [1, 0])
        let compound = Path(subpaths: [first, second])
        nonisolated(unsafe) var cancellationChecks = 0
        let mesh = Mesh.loft([compound, compound.translated(by: .unitZ)]) {
            cancellationChecks += 1
            return cancellationChecks > 1
        }

        XCTAssertEqual(mesh, .empty)
        XCTAssertGreaterThanOrEqual(cancellationChecks, 2)
    }

    func testLoftParallelTransformedCurvedCompoundPath() {
        let compound = Path(subpaths: [
            .circle(segments: 16).translated(by: [-1, 0, 0]),
            .circle(segments: 16).translated(by: [1, 0, 0]),
        ])
        let mesh = Mesh.loft([compound, compound.translated(by: .unitZ)])
        let fill = Mesh.fill(compound, faces: .front)
        let boundaryLength = fill.polygons.outlinePaths.reduce(0) { $0 + $1.length }
        let expectedSurfaceArea = fill.surfaceArea * 2 + boundaryLength

        XCTAssertTrue(mesh.isWatertight)
        XCTAssertEqual(mesh.surfaceArea, expectedSurfaceArea, accuracy: epsilon)
    }
}
