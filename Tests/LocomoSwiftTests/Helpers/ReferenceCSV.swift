//
//  ReferenceCSV.swift
//  LocomoSwiftTests
//

extension String {
  /// A straightforward record splitter, to check `CSVByteReader` against.
  func splitRecords() -> [Substring] {
    let quote = UInt8(ascii: "\""), comma = UInt8(ascii: ",")
    let lineFeed = UInt8(ascii: "\n"), carriageReturn = UInt8(ascii: "\r")

    var records: [Substring] = []
    var index = utf8.startIndex
    if utf8.starts(with: [0xEF, 0xBB, 0xBF]) { // UTF-8 byte order mark
      index = utf8.index(index, offsetBy: 3)
    }
    var recordStart = index
    var atFieldStart = true
    var inQuotes = false

    while index < utf8.endIndex {
      let byte = utf8[index]
      let next = utf8.index(after: index)
      if inQuotes {
        if byte == quote {
          if next < utf8.endIndex, utf8[next] == quote { // Escaped quote
            index = utf8.index(after: next)
            continue
          }
          inQuotes = false
        }
      } else if byte == lineFeed || byte == carriageReturn {
        if recordStart < index { records.append(self[recordStart..<index]) }
        recordStart = next
        atFieldStart = true
      } else {
        inQuotes = byte == quote && atFieldStart
        atFieldStart = byte == comma
      }
      index = next
    }
    if recordStart < index { records.append(self[recordStart..<index]) }
    return records
  }
}
