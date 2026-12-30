import Foundation

/// Metadata put together byte by byte, for what ImageIO will not write or writes only its
/// own way.
struct RawFields {
    enum Order: CaseIterable { case little, big }

    struct Field {
        let tag: Int
        let type: Int
        let count: Int
        let value: Data
    }

    /// The numbers the TIFF standard gives its types.
    private enum Kind { static let (byte, text, short, long, fraction) = (1, 2, 3, 4, 5) }

    let order: Order
    private(set) var fields: [Field] = []
    private var children: [(tag: Int, directory: RawFields)] = []

    init(_ order: Order = .little) { self.order = order }

    // MARK: Adding to it

    func text(_ tag: Int, _ text: String) -> RawFields {
        let value = Data(text.utf8) + [0]
        return adding(Field(tag: tag, type: Kind.text, count: value.count, value: value))
    }

    func bytes(_ tag: Int, _ value: Data, type: Int = Kind.byte) -> RawFields {
        adding(Field(tag: tag, type: type, count: value.count, value: value))
    }

    func short(_ tag: Int, _ values: Int...) -> RawFields { shorts(tag, values) }

    func shorts(_ tag: Int, _ values: [Int]) -> RawFields {
        adding(Field(tag: tag, type: Kind.short, count: values.count, value: packed(values, 2)))
    }

    /// With the values left to the caller, who puts them at this position of the file.
    func shorts(_ tag: Int, count: Int, at position: Int) -> RawFields {
        adding(Field(tag: tag, type: Kind.short, count: count, value: integer(position, 4)))
    }

    func long(_ tag: Int, _ values: Int...) -> RawFields { longs(tag, values) }

    func longs(_ tag: Int, _ values: [Int]) -> RawFields {
        adding(Field(tag: tag, type: Kind.long, count: values.count, value: packed(values, 4)))
    }

    func fractions(
        _ tag: Int, _ values: [(Int, Int)], type: Int = Kind.fraction
    ) -> RawFields {
        let value = packed(values.flatMap { [$0.0, $0.1] }, 4)
        return adding(Field(tag: tag, type: type, count: values.count, value: value))
    }

    func child(_ tag: Int, _ directory: RawFields) -> RawFields {
        var copy = self
        copy.children.append((tag, directory))
        return copy
    }

    private func adding(_ field: Field) -> RawFields {
        var copy = self
        copy.fields.append(field)
        return copy
    }

    // MARK: Writing it out

    func integer(_ value: Int, _ byteCount: Int) -> Data {
        let little = (0..<byteCount).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) }
        return Data(order == .little ? little : little.reversed())
    }

    private func packed(_ values: [Int], _ byteCount: Int) -> Data {
        values.reduce(into: Data()) { $0 += integer($1, byteCount) }
    }

    /// The whole structure, as a TIFF file begins and as Exif is stored in other files.
    var data: Data {
        Data((order == .little ? "II" : "MM").utf8) + integer(42, 2) + integer(8, 4)
            + directory(at: 8)
    }

    /// With something after it whose position the fields have to give.
    static func file(followedBy content: Data, _ fields: (_ start: Int) -> RawFields) -> Data {
        fields(fields(0).data.count).data + content
    }

    private func directory(at start: Int) -> Data {
        let entryCount = fields.count + children.count
        let outsideStart = start + 2 + entryCount * 12 + 4
        var entries: [(tag: Int, bytes: Data)] = []
        var outside = Data()
        for field in fields {
            let isInside = field.value.count <= 4
            let place =
                isInside
                ? field.value + Data(count: 4 - field.value.count)
                : integer(outsideStart + outside.count, 4)
            if !isInside { outside += field.value + Data(count: field.value.count % 2) }
            entries.append((field.tag, integer(field.type, 2) + integer(field.count, 4) + place))
        }
        for (tag, child) in children {
            let position = outsideStart + outside.count
            entries.append((tag, integer(Kind.long, 2) + integer(1, 4) + integer(position, 4)))
            outside += child.directory(at: position)
        }
        let listed = entries.sorted { $0.tag < $1.tag }
            .reduce(into: Data()) { $0 += integer($1.tag, 2) + $1.bytes }
        return integer(entryCount, 2) + listed + integer(0, 4) + outside
    }
}

// MARK: Photos

extension RawFields {
    /// The fields of a photo, with those about its exposure and its place one level down.
    static func photo(
        _ main: RawFields = RawFields(), exif: RawFields? = nil, position: RawFields? = nil
    ) -> RawFields {
        var fields = main
        if let exif { fields = fields.child(0x8769, exif) }
        if let position { fields = fields.child(0x8825, position) }
        return fields
    }

    typealias Fractions = [(Int, Int)]

    static func position(
        _ latitude: Fractions = [(33, 1), (30, 1), (0, 1)], _ northOrSouth: String? = "S",
        _ longitude: Fractions = [(70, 1), (15, 1), (0, 1)], _ eastOrWest: String? = "W",
        status: String? = nil
    ) -> RawFields {
        var fields = RawFields().bytes(0, Data([2, 3, 0, 0]))
        if let northOrSouth { fields = fields.text(1, northOrSouth) }
        fields = fields.fractions(2, latitude)
        if let eastOrWest { fields = fields.text(3, eastOrWest) }
        fields = fields.fractions(4, longitude)
        if let status { fields = fields.text(9, status) }
        return fields
    }

    /// As a segment of a JPEG.
    var segment: Data { RawJPEG.segment(0xE1, Data("Exif\0\0".utf8) + data) }
}

/// JPEG files put together from their segments.
enum RawJPEG {
    static func segment(_ code: UInt8, _ content: Data) -> Data {
        let length = content.count + 2
        return Data([0xFF, code, UInt8(length >> 8), UInt8(length & 0xFF)]) + content
    }

    static func packet(namespaces: [String: String], _ body: String) -> String {
        let names = namespaces.map { "xmlns:\($0)=\"\($1)\"" }.joined(separator: " ")
        return """
            <x:xmpmeta xmlns:x="adobe:ns:meta/">\
            <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
            <rdf:Description rdf:about="" \(names)>\(body)</rdf:Description></rdf:RDF></x:xmpmeta>
            """
    }

    static func segment(packet: String) -> Data {
        segment(0xE1, Data("http://ns.adobe.com/xap/1.0/\0\(packet)".utf8))
    }

    /// The file with these segments in place of those ImageIO described it with.
    static func file(_ file: Data, with segments: Data...) -> Data {
        var kept = Data()
        var position = 2
        while file[position + 1] != 0xDA {
            let end = position + 2 + Int(file[position + 2]) << 8 + Int(file[position + 3])
            if !(0xE0...0xEF).contains(file[position + 1]) { kept += file[position..<end] }
            position = end
        }
        return file.prefix(2) + segments.reduce(Data(), +) + kept + file[position...]
    }

    /// Several pictures in one file, the first of which lists them all.
    static func file(listing pictures: [Data]) -> Data {
        let label = Data("MPF\0".utf8)
        func index(_ starts: [Int]) -> Data {
            let entries = zip(pictures, starts).reduce(into: Data()) { entries, entry in
                for value in [0, entry.0.count, entry.1, 0] {
                    entries += RawFields().integer(value, 4)
                }
            }
            let fields = RawFields().bytes(0xB000, Data("0100".utf8), type: 7)
                .long(0xB001, pictures.count).bytes(0xB002, entries, type: 7)
            return segment(0xE2, label + fields.data)
        }
        // Counted from after the label, two bytes of marker and two of length.
        let indexStart = 2 + 4 + label.count
        var starts = [0]
        var position = pictures[0].count + index(pictures.map { _ in 0 }).count
        for picture in pictures.dropFirst() {
            starts.append(position - indexStart)
            position += picture.count
        }
        return pictures[0].prefix(2) + index(starts) + pictures[0].dropFirst(2)
            + pictures.dropFirst().reduce(Data(), +)
    }
}

extension Data {
    /// In any of the encodings that metadata comes in.
    func contains(_ text: String) -> Bool {
        [.utf8, .utf16BigEndian, .utf16LittleEndian].contains { (encoding: String.Encoding) in
            text.data(using: encoding).flatMap { range(of: $0) } != nil
        }
    }
}
