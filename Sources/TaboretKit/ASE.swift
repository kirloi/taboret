import Foundation

/// Adobe Swatch Exchange: big-endian blocks of named colours.
enum ASE {
    static func data(for palette: Palette) -> Data {
        var out = Data("ASEF".utf8)
        out.append(uint16: 1)
        out.append(uint16: 0)
        out.append(uint32: UInt32(palette.swatches.count + 2))
        block(0xC001, name(palette.name), into: &out)
        for swatch in palette.swatches {
            var body = name(swatch.name)
            body.append(contentsOf: Data("RGB ".utf8))
            for v in [swatch.colour.red, swatch.colour.green, swatch.colour.blue] {
                body.append(uint32: Float(v).bitPattern)
            }
            body.append(uint16: 2)
            block(0x0001, body, into: &out)
        }
        block(0xC002, Data(), into: &out)
        return out
    }

    private static func block(_ type: UInt16, _ body: Data, into out: inout Data) {
        out.append(uint16: type)
        out.append(uint32: UInt32(body.count))
        out.append(body)
    }

    private static func name(_ string: String) -> Data {
        let units = Array(string.utf16.prefix(1000)) + [0]
        var data = Data()
        data.append(uint16: UInt16(units.count))
        units.forEach { data.append(uint16: $0) }
        return data
    }

    /// Reads RGB, CMYK and grey entries. Lab is skipped.
    static func read(_ data: Data, name fallback: String) throws -> Palette {
        var reader = Reader(data: data)
        guard try reader.bytes(4) == Data("ASEF".utf8) else { throw PaletteFile.Unreadable("This isn't an ASE file.") }
        _ = try reader.uint32()
        let count = try reader.uint32()
        var palette = Palette(name: fallback)
        for _ in 0..<count {
            let type = try reader.uint16()
            var block = Reader(data: try reader.bytes(Int(try reader.uint32())))
            if type == 0xC001 {
                let group = try block.string()
                if !group.isEmpty { palette.name = group }
            } else if type == 0x0001 {
                let title = try block.string()
                let model = String(decoding: try block.bytes(4), as: UTF8.self)
                let colour: Colour
                switch model {
                case "RGB ":
                    colour = Colour(red: try block.float(), green: try block.float(), blue: try block.float())
                case "Gray":
                    let v = try block.float()
                    colour = Colour(red: v, green: v, blue: v)
                case "CMYK":
                    // Without the document's profile this is only an approximation.
                    let c = try block.float(), m = try block.float(), y = try block.float(), k = try block.float()
                    colour = Colour(red: (1 - c) * (1 - k), green: (1 - m) * (1 - k), blue: (1 - y) * (1 - k))
                default:
                    continue
                }
                palette.swatches.append(Swatch(name: title, colour: colour))
            }
        }
        return palette
    }

    /// Every read is bounds-checked: the file comes from outside.
    private struct Reader {
        let data: Data
        var offset = 0

        mutating func bytes(_ count: Int) throws -> Data {
            guard count >= 0, count <= data.count - offset else { throw PaletteFile.Unreadable("This ASE file is cut short.") }
            defer { offset += count }
            let start = data.startIndex + offset
            return Data(data[start..<start + count])
        }
        mutating func uint16() throws -> UInt16 { try bytes(2).reduce(0) { $0 << 8 | UInt16($1) } }
        mutating func uint32() throws -> UInt32 { try bytes(4).reduce(0) { $0 << 8 | UInt32($1) } }
        mutating func float() throws -> Double { Double(Float(bitPattern: try uint32())) }
        mutating func string() throws -> String {
            let units = try (0..<uint16()).map { _ in try uint16() }
            return String(decoding: units.prefix { $0 != 0 }, as: UTF16.self)
        }
    }
}

private extension Data {
    mutating func append(uint16 value: UInt16) { Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) } }
    mutating func append(uint32 value: UInt32) { Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) } }
}
