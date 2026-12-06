//
//  LCTarArchive.swift
//  LiveContainerSwiftUI
//
//  Minimal POSIX ustar (store-only) writer/reader used to export and restore
//  snapshot folders without external dependencies. Paths from archives are
//  validated before extraction.
//

import Foundation

enum LCTarError: LocalizedError {
    case invalidHeader
    case checksumMismatch
    case unsafePath
    case truncated

    var errorDescription: String? {
        switch self {
        case .invalidHeader: return "The archive contains an invalid header."
        case .checksumMismatch: return "An archive entry failed its checksum verification."
        case .unsafePath: return "The archive contains an unsafe path and was rejected."
        case .truncated: return "The archive is truncated."
        }
    }
}

enum LCTarArchive {
    private static let blockSize = 512

    static func write(files: [(name: String, url: URL)], to destination: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let handle = FileHandle(forWritingAtPath: destination.path) else {
            try Data().write(to: destination)
            guard let created = FileHandle(forWritingAtPath: destination.path) else { return }
            try writeEntries(files: files, handle: created)
            try created.close()
            return
        }
        defer { try? handle.close() }
        try handle.truncateFile(atOffset: 0)
        try writeEntries(files: files, handle: handle)
    }

    private static func writeEntries(files: [(name: String, url: URL)], handle: FileHandle) throws {
        for file in files {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.url.path)
            let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
            try handle.write(contentsOf: header(name: file.name, size: size))
            guard let source = FileHandle(forReadingFrom: file.url) else { throw LCTarError.truncated }
            defer { try? source.close() }
            var remaining = size
            while remaining > 0 {
                let chunk = try source.read(upToCount: Int(min(remaining, 1 << 20))) ?? Data()
                if chunk.isEmpty { throw LCTarError.truncated }
                try handle.write(contentsOf: chunk)
                remaining -= Int64(chunk.count)
            }
            let padding = Int((blockSize - Int(size % blockSize)) % blockSize)
            if padding > 0 {
                try handle.write(contentsOf: Data(repeating: 0, count: padding))
            }
        }
        try handle.write(contentsOf: Data(repeating: 0, count: blockSize * 2))
    }

    static func extract(from archive: URL, to directory: URL) throws -> [String] {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let handle = FileHandle(forReadingFrom: archive) else { throw LCTarError.truncated }
        defer { try? handle.close() }

        var extracted: [String] = []
        while let headerData = try handle.read(upToCount: blockSize), headerData.count == blockSize {
            if headerData.allSatisfy({ $0 == 0 }) { break }
            let name = stringField(headerData, at: 0, length: 100)
            guard !name.isEmpty else { throw LCTarError.invalidHeader }
            guard isSafe(name) else { throw LCTarError.unsafePath }
            guard validateChecksum(headerData) else { throw LCTarError.checksumMismatch }
            guard let size = octalField(headerData, at: 124, length: 12) else { throw LCTarError.invalidHeader }
            let blocks = (size + blockSize - 1) / blockSize
            let dataLength = blocks * blockSize
            guard let data = try handle.read(upToCount: dataLength), data.count == dataLength else {
                throw LCTarError.truncated
            }
            let destination = directory.appendingPathComponent(name)
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.prefix(size).write(to: destination, options: .atomic)
            extracted.append(name)
        }
        return extracted
    }

    private static func header(name: String, size: Int64) -> Data {
        var bytes = [UInt8](repeating: 0, count: blockSize)
        func put(_ text: String, _ offset: Int, _ length: Int) {
            let source = Array(text.utf8.prefix(length))
            for (index, byte) in source.enumerated() where offset + index < blockSize {
                bytes[offset + index] = byte
            }
        }
        put(name, 0, 100)
        put("0000644\0", 100, 8)
        put("0000000\0", 108, 8)
        put("0000000\0", 116, 8)
        put(String(format: "%011o", size) + "\0", 124, 12)
        put("00000000000\0", 136, 12)
        for index in 148..<156 { bytes[index] = 0x20 }
        bytes[156] = Character("0").asciiValue ?? 48
        put("ustar\0", 257, 6)
        put("00", 263, 2)
        let sum = bytes.reduce(0) { Int($0) + Int($1) }
        put(String(format: "%06o", sum) + "\0 ", 148, 8)
        return Data(bytes)
    }

    private static func stringField(_ data: Data, at offset: Int, length: Int) -> String {
        let bytes = [UInt8](data[offset..<(offset + length)])
        guard let terminator = bytes.firstIndex(of: 0) else {
            return String(decoding: bytes, as: UTF8.self)
        }
        return String(decoding: bytes[..<terminator], as: UTF8.self)
    }

    private static func octalField(_ data: Data, at offset: Int, length: Int) -> Int? {
        let text = stringField(data, at: offset, length: length).trimmingCharacters(in: .whitespaces)
        return Int(text, radix: 8)
    }

    private static func validateChecksum(_ data: Data) -> Bool {
        guard let stored = octalField(data, at: 148, length: 8) else { return false }
        var bytes = [UInt8](data)
        for index in 148..<156 { bytes[index] = 0x20 }
        return bytes.reduce(0) { Int($0) + Int($1) } == stored
    }

    private static func isSafe(_ name: String) -> Bool {
        guard !name.isEmpty, !name.hasPrefix("/") else { return false }
        let components = name.split(separator: "/")
        return !components.contains(where: { $0 == ".." || $0 == "." })
    }
}
