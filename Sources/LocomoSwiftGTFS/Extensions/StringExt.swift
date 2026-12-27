//
//  StringExt.swift
//  LocomoSwift
//
//  Created by Jérémie Patot on 20/09/2024.
//

import Foundation

// MARK: Substring

extension Substring {

  /**
   Scans for, then returns, the next GTFS field found within `self`.
   
   `nextField` scans characters within `self` for a GTFS field. It will
     scan characters until either a delimiting comma is found (which delimits
     the target field from any subsequent fields in `self`) or there are no
     more characters available to scan in `self` (i.e.,`self` is the final field
     in the substring). If a comma is embedded within the text of the target
     field, then the field must be enclosed within a pair
     of escaping double-quotation marks (and there must be no leading or
     trailing spaces before, or after, those quotation marks). `nextfield`
     mutates `self`, so upon return, `self` will begin at the
     character immediately following the extracted field (excluding any comma
     delimiter separating the target field from subsequent fields). If self contains no characters, `nextField` assumes it is
     the final field within the substring and returns an empty string as the
     field value.
   - Returns: A `String` containing the next GTFS field found within `self`.
   - Throws: `TransitParseError.quoteExpected` will be thrown if a quoted
     field is not terminated correctly. `TransitParseError.commaExpected` will
     be thrown if a comma delimiter does not immediately follow a quoted field (except for the final field).
   - Tag: Substring-nextField
   */
  mutating func nextField() throws -> String {
    let quote = UInt8(ascii: "\""), comma = UInt8(ascii: ",")

    guard utf8.first == quote else {
      guard let nextComma = utf8.firstIndex(of: comma) else {
        defer { self = self[endIndex...] }
        return String(self)
      }
      defer { self = self[utf8.index(after: nextComma)...] }
      return String(self[..<nextComma])
    }

    var field = ""
    var start = utf8.index(after: startIndex)
    while true {
      guard let nextQuote = self[start...].utf8.firstIndex(of: quote) else {
        throw LSError.quoteExpected
      }
      field += self[start..<nextQuote]
      let next = utf8.index(after: nextQuote)
      if next == endIndex {
        self = self[next...]
        return field
      }
      switch utf8[next] {
      case quote: // A doubled quote is an escaped literal quote.
        field += "\""
        start = utf8.index(after: next)
      case comma:
        self = self[utf8.index(after: next)...]
        return field
      default:
        throw LSError.commaExpected
      }
    }
  }
}

// MARK: - String

extension String {

  /**
   Returns all GTFS fields contained within `self`.
   
   `readRecord` scans `self` for GTFS fields and returns those fields as an
   array of `String`s. Fields are delimited by commas. If a comma is contained
   within a field, then the field must be escaped by enclosing it within
     quotation marks (`"`).
   - Returns: An array of `String`s containing all GTFS fields found within
     `self`.
   - Throws: `TransitError.quoteExpected` will be thrown if a quoted field is
     not terminated correctly. `TransitError.commaExpected` will be thrown if a
     comma delimiter does not immediately follow a quoted field (except for the
     final field).
   - Tag: String-readRecord
   */
    public func readRecord() throws -> [String] {
        var remainder = self[..<self.endIndex]
        var result: [String] = []
        do {
            while !remainder.isEmpty {
                try result.append(remainder.nextField())
            }
            // In the case that the record ends with a comma, then there is
            // an extra field that was not detected by `nextField` and we
            // add it as an empty string
            if self.utf8.last == UInt8(ascii: ",") {
                result.append("")
            }
            
        } catch let error {
            throw error
        }
        return result
    }

  /**
   Returns all GTFS header fields contained within `self`.
   
   `readHeader` scans `self` for contained GTFS header fields and returns them
     as an array of header `FieldType`s. Header fields are delimited by commas.
     If a comma is contained within a header field, then the field must be
     escaped by enclosing it within quotation marks (`"`). If `readHeader` cannot
     find a `FieldType` that corresponds to a known GTFS field, it will discard
     the errant field and continue scanning.
   - Returns: An array of `String`s containing all GTFS header fields found
     within `self`.
   - Throws: `TransitError.quoteExpected` will be thrown if a quoted field is
     not terminated correctly. `TransitError.commaExpected` will be thrown if a
     comma delimiter does not immediately follow a quoted field (except for the
     final field).
   - Tag: String-readHeader
   */
    public func readHeader<FieldType: RawRepresentable>() throws -> [FieldType]
    where FieldType.RawValue == String {
        let components = try self.readRecord()
        return components.map {
            if let headerField = FieldType(rawValue: $0.trimmingCharacters(in: .whitespaces)) {
                return headerField
            } else {
                return FieldType(rawValue: "nonstandard")!
            }
        }
    }

  /**
   The ``LSColor`` representation of `self` or `nil` if `self` cannot be
     represented as a color.

   `color` returns an ``LSColor`` representation of `self` whenever `self`
     consists of either six or eight hexadecimal characters, optionally preceded
     by the octothorp (`#`) character; it returns `nil` otherwise. The color
     encoding should be RGB (for six characters) or RGBA (for eight characters).
     If the encoding is six characters, then a value of 1.0 will be used as an
     alpha value.

   On Apple platforms, bridge to `CGColor` via ``LSColor/cgColor``.
   - Tag: String-color
   */
  var color: LSColor? {
    var hexString = self
    guard !hexString.isEmpty else { return nil }
    if hexString.hasPrefix("#") {
      let start = self.index(hexString.startIndex, offsetBy: 1)
      hexString = String(self[start...])
    }
    let red, green, blue, alpha: Double
    var hexNumber: UInt64 = 0
    let scanner = Scanner(string: hexString)
    if scanner.scanHexInt64(&hexNumber) {
      if hexString.count == 8 {
        red   = Double((hexNumber & 0xff000000) >> 24) / 255
        green = Double((hexNumber & 0x00ff0000) >> 16) / 255
        blue  = Double((hexNumber & 0x0000ff00) >>  8) / 255
        alpha = Double( hexNumber & 0x000000ff) / 255
      } else if hexString.count == 6 {
        red   = Double((hexNumber & 0x00ff0000) >> 16) / 255
        green = Double((hexNumber & 0x0000ff00) >>  8) / 255
        blue  = Double( hexNumber & 0x000000ff) / 255
        alpha = 1.0
      } else {
        return nil
      }
      return LSColor(red: red, green: green, blue: blue, alpha: alpha)
    }
    return nil
  }
}
