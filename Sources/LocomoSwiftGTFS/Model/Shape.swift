//
//  Shape.swift
//  LocomoSwift
//
//  Created by Jérémie Patot on 15/03/2026.
//

import Foundation

// MARK: ShapeField

/// Describes the various fields found within a ``ShapePoint`` record or header.
///
/// `ShapeField`s are generally members of arrays that enumerate
/// the fields found within a ``ShapePoint`` record or header. The following,
/// for example, returns the array of shape fields found within
/// the `myShapes` feed header:
/// ```swift
///   let fields = myShapes.headerFields
/// ```
///
/// Use `rawValue` to obtain the GTFS shape field name
/// associated with a `ShapeField` value as a `String`:
/// ```swift
///   let gtfsField = ShapeField.shapeID.rawValue  //  Returns "shape_id"
/// ```
public enum ShapeField: String, Hashable, Sendable {
    /// Shape ID field.
    case shapeID = "shape_id"
    /// Shape point latitude field.
    case latitude = "shape_pt_lat"
    /// Shape point longitude field.
    case longitude = "shape_pt_lon"
    /// Shape point sequence field.
    case sequence = "shape_pt_sequence"
    /// Shape distance traveled field (optional).
    case distanceTraveled = "shape_dist_traveled"
    /// Used when a nonstandard field is found within a GTFS feed.
    case nonstandard = "nonstandard"
}

// MARK: - ShapePoint

/// A representation of a single point in a GTFS shape.
public struct ShapePoint: Hashable, Identifiable, Sendable {
    public var shapeID: LSID
    public var latitude: Double
    public var longitude: Double
    public var distanceTraveled: Double?
    private var number: UInt32 = 0

    /// The position of the point in the shape. Numbers increase along the
    /// shape, but may skip values.
    public var sequence: UInt {
        get { UInt(number) }
        set { number = UInt32(clamping: newValue) }
    }

    /// A shape, and the position of a point in it.
    public struct ID: Hashable, Sendable {
        public let shapeID: LSID
        public let sequence: UInt

        public init(shapeID: LSID, sequence: UInt) {
            self.shapeID = shapeID
            self.sequence = sequence
        }
    }

    public var id: ID { ID(shapeID: shapeID, sequence: sequence) }

    public init(
        shapeID: LSID,
        latitude: Double,
        longitude: Double,
        sequence: UInt,
        distanceTraveled: Double? = nil
    ) {
        self.shapeID = shapeID
        self.latitude = latitude
        self.longitude = longitude
        self.distanceTraveled = distanceTraveled
        self.sequence = sequence
    }
}

extension ShapePoint: CustomStringConvertible {
    public var description: String {
        return "ShapePoint: \(self.shapeID) seq=\(self.sequence) (\(self.latitude), \(self.longitude))"
    }
}

// MARK: - Shapes

/// A collection of shape points parsed from a GTFS shapes.txt file.
///
/// - Tag: Shapes
public struct Shapes: Identifiable, RandomAccessCollection, Sendable {
    public let id = UUID()
    public var headerFields = [ShapeField]()
    public var points = [ShapePoint]()

    public var startIndex: Int { points.startIndex }
    public var endIndex: Int { points.endIndex }

    public subscript(index: Int) -> ShapePoint {
        get {
            return points[index]
        }
        set(newValue) {
            points[index] = newValue
        }
    }

    mutating func add(_ point: ShapePoint) {
        self.points.append(point)
    }

    mutating func remove(_ point: ShapePoint) {
        self.points.removeAll { $0 == point }
    }

    init<S: Sequence>(_ sequence: S)
    where S.Iterator.Element == ShapePoint {
        for point in sequence {
            self.add(point)
        }
    }

    /// Initialize shapes dataset from a CSV string.
    ///
    /// - Throws: The first malformed row or value. ``Feed`` can load the rest of
    ///   a damaged file instead, see ``Feed/LoadingMode/lenient``.
    public init(from content: String) throws {
        var log = FeedIssueLog(file: "shapes.txt", mode: .strict)
        try self.init(from: content, log: &log)
    }

    init(from content: String, log: inout FeedIssueLog) throws {
        var shapeIDs = StringPool()
        var sequences = SequenceReader(isLenient: log.isLenient)
        (headerFields, points) = try CSVByteReader.readTable(
            content, keys: [.shapeID, .latitude, .longitude], expected: [.sequence], log: &log,
            makeRow: { ShapePoint(shapeID: "", latitude: 0, longitude: 0, sequence: 0) },
            assign: { point, column, field, values, log in
                func coordinate() throws -> Double {
                    if let value = values.double(field) { return value }
                    if !log.skipsRow {
                        try log.reject(.skippedRow, column: column.rawValue, value: values.string(field))
                    }
                    return 0
                }
                switch column {
                case .shapeID: point.shapeID = shapeIDs.string(field, in: values)
                case .latitude: point.latitude = try coordinate()
                case .longitude: point.longitude = try coordinate()
                case .sequence: try sequences.read(field, column, values, &log)
                case .distanceTraveled: point.distanceTraveled = values.double(field)
                case .nonstandard: break
                }
            },
            finish: { $0.sequence = sequences.next(for: $0.shapeID) }
        )
        try removeStrayPoints(from: content, log: &log)
    }

    /// Initialize shapes dataset from file.
    public init(from url: URL) throws {
        try self.init(from: String(contentsOf: url, encoding: .utf8))
    }

    /// Returns all points for a given shape ID, sorted by sequence number.
    ///
    /// This reads the whole collection. To look up many shapes, use
    /// ``FeedIndex/points(forShape:)``.
    public func pointsForShape(_ shapeID: String) -> [ShapePoint] {
        return points
            .filter { $0.shapeID == shapeID }
            .sorted { $0.sequence < $1.sequence }
    }

    /// Returns all unique shape IDs in this collection.
    public var shapeIDs: Set<String> {
        Set(points.map { $0.shapeID })
    }
}

extension Shapes {
    public typealias Iterator = IndexingIterator<[ShapePoint]>

    public func makeIterator() -> Iterator {
        return points.makeIterator()
    }
}

extension Shapes {
    public init(_ points: [ShapePoint]) {
        self.points = points
    }
}
