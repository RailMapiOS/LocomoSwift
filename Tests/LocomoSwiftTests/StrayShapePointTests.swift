//
//  StrayShapePointTests.swift
//  LocomoSwiftTests
//

import Foundation
import Testing
@testable import LocomoSwiftGTFS

@Suite("Stray Shape Points")
struct StrayShapePointTests {
    private static let header = "shape_id,shape_pt_lat,shape_pt_lon,shape_pt_sequence"
    /// The real shape around Brussels: the third point is 30 km away.
    private static let brussels = [
        "X,50.82932,4.32900,1", "X,50.83033,4.33004,2", "X,51.0,4.0,3", "X,50.83392,4.33323,4", "X,50.83410,4.33340,5",
    ]

    private static func load(_ rows: [String]) throws -> (shapes: Shapes, issues: [FeedIssue]) {
        var log = FeedIssueLog(file: "shapes.txt", mode: .lenient)
        let shapes = try Shapes(from: ([header] + rows).joined(separator: "\n"), log: &log)
        return (shapes, log.issues)
    }

    @Test("A point far away from a continuous line is left out and reported")
    func strayPoint() throws {
        let (shapes, issues) = try Self.load(Self.brussels)
        #expect(shapes.map(\.sequence) == [1, 2, 4, 5])
        let issue = try #require(issues.first)
        #expect(issues.count == 1)
        #expect(issue.kind == .skippedRow)
        #expect(issue.line == 4)
        #expect(issue.value == "51.0, 4.0")
        #expect(issue.count == 1)
    }

    @Test("Several stray points are counted together")
    func severalStrayPoints() throws {
        let second = Self.brussels.map { "Y" + $0.dropFirst() }
        let (shapes, issues) = try Self.load(Self.brussels + second)
        #expect(shapes.count == 8)
        #expect(issues.map(\.count) == [2])
        #expect(issues.map(\.line) == [4])
    }

    @Test("Strict mode throws, and says where the point is")
    func strictMode() {
        let content = ([Self.header] + Self.brussels).joined(separator: "\n")
        let issue = #expect(throws: FeedIssue.self) { try Shapes(from: content) }
        #expect(issue?.line == 4)
        #expect(issue?.value == "51.0, 4.0")
    }

    @Test("Real lines are kept whole", arguments: [
        // A bus that turns around 1 km away, as FlixBus does in Bari.
        ["X,41.1251,16.8620,1", "X,41.1250,16.8621,2", "X,41.1171,16.8710,3", "X,41.1250,16.8621,4", "X,41.1251,16.8620,5"],
        // Straight lines between stops: a round trip to an airport.
        ["X,48.60,2.00,1", "X,48.84,2.37,2", "X,49.01,2.55,3", "X,48.84,2.37,4", "X,48.60,2.00,5"],
        // A long straight section, which does not come back.
        ["X,48.840,2.370,1", "X,48.841,2.371,2", "X,49.100,2.600,3", "X,49.101,2.601,4", "X,49.102,2.602,5"],
        // Two shapes one after the other.
        ["X,48.840,2.370,1", "X,48.841,2.371,2", "Y,51.000,4.000,1", "Z,48.842,2.372,1", "Z,48.843,2.373,2"],
        // A line along the 180th meridian.
        ["X,-16.8,179.9990,1", "X,-16.8,179.9995,2", "X,-16.8,-179.9995,3", "X,-16.8,179.9995,4", "X,-16.8,179.9990,5"],
        // Too short to tell.
        ["X,50.83033,4.33004,1", "X,51.0,4.0,2", "X,50.83392,4.33323,3"],
    ])
    func realLines(rows: [String]) throws {
        let (shapes, issues) = try Self.load(rows)
        #expect(shapes.count == rows.count)
        #expect(issues.isEmpty)
    }
}
