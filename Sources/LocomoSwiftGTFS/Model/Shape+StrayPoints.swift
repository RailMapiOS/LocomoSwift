//
//  Shape+StrayPoints.swift
//  LocomoSwift
//

import Foundation

/// Some producers leave a placeholder among the points of a shape. In December
/// 2026, the Eurostar shape from Paris to Dortmund went from Brussels to
/// (51.0, 4.0), 30 km away, and back to Brussels.
extension Shapes {
    /// How far a stray point is from the points before and after it, in kilometers.
    private static let strayDistance = 10.0
    /// How close to each other the points around it are, in kilometers.
    private static let nearbyDistance = 1.0

    /// Removes the points far away from a line that is otherwise continuous.
    ///
    /// Buses do leave a road and come back to it, to serve an airport for
    /// example. So a point is removed only if the two points before it and the
    /// two after it are close together: a shape that detailed does not cover
    /// 10 km in one step.
    mutating func removeStrayPoints(from content: String, log: inout FeedIssueLog) throws {
        let strays = points.indices.filter(isStray)
        for index in strays {
            let point = points[index]
            log.beginRow()
            do {
                try log.reject(.skippedRow, value: "\(point.latitude), \(point.longitude)", reason: StrayPointError())
            } catch var issue as FeedIssue {
                issue.line = Self.line(of: point, in: content)
                throw issue
            }
            log.endRow { Self.line(of: point, in: content) }
        }
        for index in strays.reversed() { points.remove(at: index) }
    }

    private func isStray(_ index: Int) -> Bool {
        // Nearly all points are close to the one before: rule them out quickly.
        guard index >= 2, index < points.count - 2,
              abs(points[index].latitude - points[index - 1].latitude) > 0.05
                || abs(points[index].longitude - points[index - 1].longitude) > 0.05
        else { return false }

        let window = points[index - 2...index + 2]
        guard window.allSatisfy({ $0.shapeID == points[index].shapeID }),
              zip(window, window.dropFirst()).allSatisfy({ $0.sequence < $1.sequence })
        else { return false }

        return distance(index - 1, index) > Self.strayDistance
            && distance(index, index + 1) > Self.strayDistance
            && distance(index - 1, index + 1) < Self.nearbyDistance
            && distance(index - 2, index - 1) < Self.nearbyDistance
            && distance(index + 1, index + 2) < Self.nearbyDistance
    }

    /// An approximate distance in kilometers, precise enough for a threshold.
    private func distance(_ first: Int, _ second: Int) -> Double {
        let (a, b) = (points[first], points[second])
        let radians = Double.pi / 180
        let x = (b.longitude - a.longitude).remainder(dividingBy: 360) * cos((a.latitude + b.latitude) / 2 * radians)
        let y = b.latitude - a.latitude
        return 6371 * radians * (x * x + y * y).squareRoot()
    }

    /// Reads the file again to find a point: this is rare, and storing the line
    /// of every point would take a lot of memory.
    private static func line(of point: ShapePoint, in content: String) -> Int? {
        var content = content
        return content.withUTF8 { bytes in
            let values = CSVByteReader(bytes)
            var reader = values
            guard let columns: [ShapeField] = try? reader.readHeader() else { return nil }
            while reader.advanceToNextRecord() {
                let start = reader.position
                var matches = 0
                do {
                    _ = try reader.readRecord { index, field in
                        guard index < columns.count else { return }
                        switch columns[index] {
                        case .shapeID where values.string(field) == point.shapeID: matches += 1
                        case .latitude where values.double(field) == point.latitude: matches += 1
                        case .longitude where values.double(field) == point.longitude: matches += 1
                        default: break
                        }
                    }
                } catch {
                    reader.skipLine(from: start)
                }
                if matches == 3 { return values.lineNumber(at: start) }
            }
            return nil
        }
    }

    private struct StrayPointError: LocalizedError {
        var errorDescription: String? { "The point is more than 10 km away from the points around it" }
    }
}
