//
//  LCIPAAnalysis.swift
//  LiveContainerSwiftUI
//
//  Read-only IPA metadata analyzer. It never patches, signs or moves the source
//  IPA; extraction happens in a unique temporary directory and is cleaned up.
//

import Foundation

struct LCIPAAnalysis: Equatable {
    let fileName: String
    let appName: String
    let bundleID: String
    let version: String
    let build: String
    let minimumOS: String
    let architectures: [String]
    let frameworks: [String]
    let dylibs: [String]
    let entitlementKeys: [String]
    let hasProvisioningProfile: Bool
    let size: Int64
    let warnings: [String]

    static func == (lhs: LCIPAAnalysis, rhs: LCIPAAnalysis) -> Bool {
        lhs.bundleID == rhs.bundleID && lhs.version == rhs.version && lhs.build == rhs.build
    }
}

enum LCIPAAnalysisError: LocalizedError {
    case unreadable
    case notAnIPA
    case noAppBundle
    case noInfoPlist

    var errorDescription: String? {
        switch self {
        case .unreadable: return "Cannot read the selected file."
        case .notAnIPA: return "The archive could not be extracted as an IPA."
        case .noAppBundle: return "No .app bundle was found in Payload."
        case .noInfoPlist: return "Info.plist is missing or unreadable."
        }
    }
}

enum LCIPAAnalyzer {
    static func analyze(fileURL: URL) async throws -> LCIPAAnalysis {
        let fm = FileManager.default
        let attributes = try fm.attributesOfItem(atPath: fileURL.path)
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0

        let workDir = fm.temporaryDirectory
            .appendingPathComponent("LCIPAWorkshop-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workDir) }

        let progress = Progress.discreteProgress(totalUnitCount: 100)
        let result = extract(fileURL.path, workDir.path, progress)
        guard result == 0 else { throw LCIPAAnalysisError.notAnIPA }

        let payload = workDir.appendingPathComponent("Payload", isDirectory: true)
        let contents = (try? fm.contentsOfDirectory(atPath: payload.path)) ?? []
        guard let appName = contents.first(where: { $0.hasSuffix(".app") }) else {
            throw LCIPAAnalysisError.noAppBundle
        }
        let appURL = payload.appendingPathComponent(appName, isDirectory: true)

        guard
            let info = NSDictionary(contentsOf: appURL.appendingPathComponent("Info.plist")),
            let plist = info as? [String: Any]
        else {
            throw LCIPAAnalysisError.noInfoPlist
        }

        let executable = plist["CFBundleExecutable"] as? String
        let execURL = executable.map { appURL.appendingPathComponent($0) }
        let archs = execURL.map { LCPureMachOParser.architectures(in: $0) } ?? []
        let allFiles = (try? fm.contentsOfDirectory(atPath: appURL.path)) ?? []
        let frameworks = allFiles.filter { $0.hasSuffix(".framework") }.sorted()
        let dylibs = allFiles.filter { $0.hasSuffix(".dylib") }.sorted()

        let entitlementsURL = appURL.appendingPathComponent("archived-expanded-entitlements.xcent")
        let entitlements = NSDictionary(contentsOf: entitlementsURL) as? [String: Any]
        let entitlementKeys = entitlements?.keys.sorted() ?? []

        var warnings: [String] = []
        if executable == nil { warnings.append("CFBundleExecutable is missing.") }
        if archs.isEmpty { warnings.append("No 64-bit Mach-O architecture could be read.") }
        if entitlementKeys.isEmpty { warnings.append("No embedded entitlements file was found.") }

        return LCIPAAnalysis(
            fileName: fileURL.lastPathComponent,
            appName: plist["CFBundleDisplayName"] as? String ?? plist["CFBundleName"] as? String ?? appName,
            bundleID: plist["CFBundleIdentifier"] as? String ?? "unknown",
            version: plist["CFBundleShortVersionString"] as? String ?? "unknown",
            build: plist["CFBundleVersion"] as? String ?? "unknown",
            minimumOS: plist["MinimumOSVersion"] as? String ?? "unknown",
            architectures: archs,
            frameworks: frameworks,
            dylibs: dylibs,
            entitlementKeys: entitlementKeys,
            hasProvisioningProfile: fm.fileExists(atPath: appURL.appendingPathComponent("embedded.mobileprovision").path),
            size: size,
            warnings: warnings
        )
    }
}

enum LCPureMachOParser {
    private static let fatMagic: UInt32 = 0xcafebabe
    private static let fatMagic64: UInt32 = 0xcafebabf
    private static let machMagic64: UInt32 = 0xfeedfacf
    private static let machMagic: UInt32 = 0xfeedface

    static func architectures(in url: URL) -> [String] {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count >= 8 else { return [] }
        let bytes = [UInt8](data.prefix(1_048_576))
        guard bytes.count >= 8 else { return [] }

        func u32be(_ offset: Int) -> UInt32? {
            guard offset >= 0, offset + 4 <= bytes.count else { return nil }
            return UInt32(bytes[offset]) << 24 | UInt32(bytes[offset + 1]) << 16 |
                   UInt32(bytes[offset + 2]) << 8 | UInt32(bytes[offset + 3])
        }

        guard let beMagic = u32be(0) else { return [] }
        if beMagic == fatMagic || beMagic == fatMagic64 {
            let is64 = beMagic == fatMagic64
            guard let count = u32be(4) else { return [] }
            var result: [String] = []
            let entrySize = is64 ? 32 : 20
            for index in 0..<Int(min(count, 64)) {
                let offset = 8 + index * entrySize
                guard let cpu = u32be(offset) else { break }
                result.append(cpuName(cpu))
            }
            return result
        }

        let leMagic = beMagic.byteSwapped
        if leMagic == machMagic || leMagic == machMagic64 {
            guard let beCPU = u32be(4) else { return [] }
            return [cpuName(beCPU.byteSwapped)]
        }
        return []
    }

    private static func cpuName(_ cpu: UInt32) -> String {
        switch cpu {
        case 12: return "arm"
        case 0x0100_000c: return "arm64"
        case 0x0200_000c: return "arm64e"
        case 0x0100_0007: return "x86_64"
        case 7: return "x86"
        default: return String(format: "cpu-0x%X", cpu)
        }
    }
}
