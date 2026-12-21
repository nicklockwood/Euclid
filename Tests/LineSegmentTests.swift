//
//  LineSegmentTests.swift
//  EuclidTests
//
//  Created by Nick Lockwood on 24/07/2021.
//  Copyright © 2021 Nick Lockwood. All rights reserved.
//

@testable import Euclid
import XCTest

final class LineSegmentTests: XCTestCase {
    // MARK: Vector distance

    func testDistanceFromPoint() {
        let l = LineSegment(unchecked: -.unitX, .unitX)
        let p0 = Vector(0, 1, 0), p1 = Vector(-2, 1, 0), p2 = Vector(2, 1, 0)
        XCTAssertEqual(l.distance(from: p0), 1)
        XCTAssertEqual(l.distance(from: p1), sqrt(2))
        XCTAssertEqual(l.distance(from: p2), sqrt(2))
    }

    // MARK: Contains point

    func testContainsPoint() {
        let line = LineSegment(unchecked: [-2, -1, 0], [2, 1, 0])
        let point = Vector(-1, -0.5, 0)
        XCTAssert(line.intersects(point))
    }

    func testIntersectsInteriorPointWithDistanceTolerance() {
        let segment = LineSegment(unchecked: .zero, .unitX)
        XCTAssertTrue(segment.intersects(.zero))
        XCTAssertFalse(segment.intersects(.zero, includingEndpoints: false))
        XCTAssertFalse(segment.intersects(.unitX, includingEndpoints: false))
        XCTAssertTrue(segment.intersects([0.5, 0.001], includingEndpoints: false, distanceTolerance: 0.002))
        XCTAssertFalse(segment.intersects([0.5, 0.001], includingEndpoints: false, distanceTolerance: 0.0005))
    }

    func testDoesNotContainPoint() {
        let line = LineSegment(unchecked: [-2, -1, 0], [2, 1, 0])
        XCTAssertFalse(line.intersects([-1, -0.6, 0]))
    }

    func testDoesNotContainPointBeforeStart() {
        let line = LineSegment(unchecked: [-2, -1, 0], [2, 1, 0])
        XCTAssertFalse(line.intersects([-3, -1.5, 0]))
    }

    func testDoesNotContainPointAfterEnd() {
        let line = LineSegment(unchecked: [-2, -1, 0], [2, 1, 0])
        XCTAssertFalse(line.intersects([4, 2, 0]))
    }

    // MARK: Line intersection

    func testClosestPointAtEndpoint() throws {
        let s = try XCTUnwrap(LineSegment(start: [0, 0], end: [1, 0]))
        let line = try XCTUnwrap(Line(origin: [2, 0], direction: [1, 1]))
        XCTAssertEqual(s.distance(from: line), s.end.distance(from: line), accuracy: 1e-8)
    }

    func testSegmentCrossingLine() {
        let a = LineSegment(unchecked: [-1, -1, 0], [1, 1, 0])
        let b = Line(unchecked: [0, 0, 0], direction: [1, 0, 0])
        XCTAssertTrue(a.intersects(b))
        XCTAssertTrue(b.intersects(a))
        let intersection = a.intersection(with: b)
        XCTAssertEqual(intersection, [0, 0, 0])
        XCTAssertEqual(b.intersection(with: a), intersection)
    }

    func testSegmentTouchingLine() {
        let a = LineSegment(unchecked: [-1, -1, 0], [0, 0, 0])
        let b = Line(unchecked: [0, 0, 0], direction: [1, 0, 0])
        XCTAssertTrue(a.intersects(b))
        XCTAssertTrue(b.intersects(a))
        let intersection = a.intersection(with: b)
        XCTAssertEqual(intersection, [0, 0, 0])
        XCTAssertEqual(b.intersection(with: a), intersection)
    }

    // MARK: Line Segment intersection

    func testCloseEndpointsDoNotImplyACrossing() throws {
        let a = try XCTUnwrap(LineSegment(start: .zero, end: .unitX))
        let b = try XCTUnwrap(LineSegment(start: [0.25, epsilon / 2], end: [0.75, 0.001]))
        XCTAssertEqual(a.distance(from: b), epsilon / 2, accuracy: 1e-12)
        XCTAssertEqual(b.distance(from: a), epsilon / 2, accuracy: 1e-12)
        XCTAssertFalse(a.intersects(b))
        XCTAssertFalse(b.intersects(a))
    }

    func testOverlappingSegments() throws {
        let a = try XCTUnwrap(LineSegment(start: [0, 0], end: [2, 0]))
        let b = try XCTUnwrap(LineSegment(start: [1, 0], end: [3, 0]))
        XCTAssertEqual(a.distance(from: b), 0)
        XCTAssertEqual(a.distance(from: b), b.distance(from: a))
        XCTAssertTrue(a.intersects(b))
        XCTAssertTrue(b.intersects(a))
    }

    func testCoincidentSegments() {
        let a = LineSegment(unchecked: [-1, -1, 0], [1, 1, 0])
        XCTAssertTrue(a.intersects(a))
        XCTAssertEqual(a.intersection(with: a), a.start)
    }

    func testSegmentCrossingSegment() {
        let a = LineSegment(unchecked: [-1, -1, 0], [1, 1, 0])
        let b = LineSegment(unchecked: [-1, 0, 0], [1, 0, 0])
        XCTAssertTrue(a.intersects(b))
        XCTAssertTrue(b.intersects(a))
        let intersection = a.intersection(with: b)
        XCTAssertEqual(intersection, [0, 0, 0])
        XCTAssertEqual(b.intersection(with: a), intersection)
    }

    func testSegmentTouchingSegment() {
        let a = LineSegment(unchecked: [-1, -1, 0], [0, 0, 0])
        let b = LineSegment(unchecked: [-1, 0, 0], [1, 0, 0])
        XCTAssertTrue(a.intersects(b))
        XCTAssertTrue(b.intersects(a))
        let intersection = a.intersection(with: b)
        XCTAssertEqual(intersection, [0, 0, 0])
        XCTAssertEqual(b.intersection(with: a), intersection)
    }

    func testSegmentTouchingOrthogonalSegment() {
        let a = LineSegment(unchecked: [0, -1, 0], [0, 0, 0])
        let b = LineSegment(unchecked: [-1, 0, 0], [1, 0, 0])
        XCTAssertTrue(a.intersects(b))
        XCTAssertTrue(b.intersects(a))
        let intersection = a.intersection(with: b)
        XCTAssertEqual(intersection, [0, 0, 0])
        XCTAssertEqual(b.intersection(with: a), intersection)
    }
}
