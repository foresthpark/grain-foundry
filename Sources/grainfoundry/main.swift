import Foundation
import GrainFoundryCore

let usage = """
    grainfoundry — bake Hald CLUT film looks into Capture One camera ICC profiles

    USAGE
      grainfoundry scan [--app PATH] [--camera TEXT] [--all]
      grainfoundry inspect FILE...
      grainfoundry compare --native TIFF --look PNG --baked TIFF... [--strength PCT] [--heatmap DIR]
      grainfoundry measure --base NAME|PATH... --look PNG|DIR|identity... [--strength PCT...]
                           [--gamut extend|clip] [--grid N [--resample trilinear|tetrahedral]]
                           [--samples N] [--seed N] [--app PATH]
      grainfoundry compose --base NAME|PATH... --look PNG|DIR|identity... --out DIR
                           [--strength PCT...] [--gamut extend|clip] [--grid N [--resample trilinear|tetrahedral]]
                           [--app PATH] [--force]

    --base takes a bundled profile name (e.g. FujiX100VI-Generic) or an .icc/.icm path.
    --look takes Hald CLUT PNGs or folders (searched recursively).
    --grid sets the camera CLUT size per axis (default 65, or the base grid at 0% strength; most bases are 33),
    filling new points trilinearly (matches ColorSync) unless --resample tetrahedral.
    Defaults: --strength 100, --gamut extend (clip for B&W looks). Existing files are never overwritten without --force.
    """

struct UsageError: Error, CustomStringConvertible { let description: String }

/// Collects `--flag value...` lists and bare `--switch` flags.
struct Arguments {
    var values: [String: [String]] = [:]
    var positional: [String] = []

    init(_ args: ArraySlice<String>, switches: Set<String>) {
        var current: String?
        for arg in args {
            if arg.hasPrefix("--") {
                current = switches.contains(arg) ? nil : arg
                values[arg, default: []] += []
            } else if let flag = current {
                values[flag, default: []].append(arg)
            } else {
                positional.append(arg)
            }
        }
    }

    func has(_ flag: String) -> Bool { values[flag] != nil }
    func list(_ flag: String) -> [String] { values[flag] ?? [] }
    func single(_ flag: String) -> String? { values[flag]?.last }
}

func installation(_ arguments: Arguments) throws -> CaptureOneInstallation {
    if let path = arguments.single("--app") { return try CaptureOneInstallation(appURL: URL(filePath: path)) }
    guard let found = CaptureOneInstallation.discover().first else { throw FoundryError.captureOneNotFound }
    return found
}

func scan(_ arguments: Arguments) throws {
    let install = try installation(arguments)
    let filter = arguments.single("--camera")?.lowercased()
    let profiles = try install.inputProfiles().filter { filter == nil || $0.name.lowercased().contains(filter!) }
    let supported = profiles.filter { $0.unsupportedReason == nil }
    print("Capture One \(install.version) at \(install.appURL.path)")
    print("\(profiles.count) input profiles, \(supported.count) supported\n")
    for profile in arguments.has("--all") ? profiles : supported {
        print(profile.unsupportedReason.map { "✗ \(profile.name)  — \($0)" } ?? "✓ \(profile.name)")
    }
}

func inspect(_ arguments: Arguments) throws {
    for path in arguments.positional {
        let url = URL(filePath: path)
        print(url.lastPathComponent)
        if url.pathExtension.lowercased() == "png" {
            let hald = try HaldCLUT(contentsOf: url)
            print("  Hald level \(hald.level) (\(hald.nodesPerAxis)³ nodes), \(hald.bitDepth)-bit \(hald.isMonochrome ? "grayscale" : "RGB")")
            continue
        }
        let profile = try ICCProfile(contentsOf: url)
        print("  desc: \(profile.description ?? "-")")
        print("  cprt: \(profile.copyright ?? "-")")
        print("  tags: \(profile.tags.map { $0.signature.debugDescription }.joined(separator: " "))")
        for lut in profile.transforms {
            print("  \(lut.tag): mft2 grid \(lut.gridPoints), input curves \(lut.inputEntries), output curves \(lut.outputEntries)")
        }
    }
}

/// A look named on the command line: a Hald PNG, or the built-in `identity` (noise-floor and CMM tests).
struct LookSource {
    let name: String
    let url: URL?

    func load() throws -> HaldCLUT {
        try url.map(HaldCLUT.init(contentsOf:)) ?? HaldCLUT.identity(level: 8)
    }

    var credit: String { url.map(lookCredit) ?? "Look: identity (no change), Grain Foundry test profile" }
}

/// Expands `identity`, PNG files and folders (searched recursively) into looks.
func lookSources(_ arguments: [String]) -> [LookSource] {
    arguments.flatMap { argument -> [LookSource] in
        if argument == "identity" { return [LookSource(name: "identity", url: nil)] }
        let url = URL(filePath: argument)
        guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            return [LookSource(name: url.deletingPathExtension().lastPathComponent, url: url)]
        }
        let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)
        return (walker?.allObjects as? [URL] ?? []).filter { $0.pathExtension.lowercased() == "png" }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
            .map { LookSource(name: $0.deletingPathExtension().lastPathComponent, url: $0) }
    }
}

func baseURL(_ name: String, _ arguments: Arguments) throws -> URL {
    if FileManager.default.fileExists(atPath: name) { return URL(filePath: name) }
    guard let url = try installation(arguments).profile(named: name) else {
        throw UsageError(description: "no file or bundled Capture One profile named \(name)")
    }
    return url
}

func safeFileName(_ name: String) -> String {
    String(name.precomposedStringWithCanonicalMapping.map { "/:\\".contains($0) || $0.isNewline ? "_" : $0 }.prefix(200))
}

/// Credits the RawTherapee collection only when the look sits under that collection's README.
func lookCredit(_ lookURL: URL) -> String {
    let name = lookURL.deletingPathExtension().lastPathComponent
    var folder = lookURL.deletingLastPathComponent()
    while folder.pathComponents.count > 1 {
        let readme = (try? String(contentsOf: folder.appending(path: "README.txt"), encoding: .utf8)) ?? ""
        if readme.contains("RawTherapee Film Simulation Collection") {
            return "Look: \(name), RawTherapee Film Simulation Collection (CC BY-SA 4.0, Pat David, Pavlov Dmitry, Michael Ezra)"
        }
        folder = folder.deletingLastPathComponent()
    }
    return "Look: \(name) (source and license not recorded)"
}

/// Composes every base × look × strength. Returns the number of failed jobs.
func compose(_ arguments: Arguments) throws -> Int {
    let bases = arguments.list("--base"), looks = lookSources(arguments.list("--look"))
    guard !bases.isEmpty, !looks.isEmpty, let outPath = arguments.single("--out") else {
        throw UsageError(description: "compose needs --base, --look and --out")
    }
    let strengths = try arguments.list("--strength").map { value -> Int in
        guard let pct = Int(value) else { throw UsageError(description: "strength \(value) is not an integer") }
        return pct
    }
    let requestedGamut = try arguments.single("--gamut").map { value -> GamutPolicy in
        guard let policy = GamutPolicy(rawValue: value) else { throw UsageError(description: "gamut must be extend or clip") }
        return policy
    }
    let grid = try gridArgument(arguments), resampling = try resamplingArgument(arguments)
    let outDir = URL(filePath: outPath)
    try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

    let jobCount = bases.count * looks.count * max(strengths.count, 1)
    print("Composing \(jobCount) profiles into \(outDir.path)")
    var failures = 0
    var producedNames = Set<String>()
    for baseName in bases {
        let base: (profile: ICCProfile, info: BaseProfile)
        do {
            let url = try baseURL(baseName, arguments)
            base = (try ICCProfile(contentsOf: url), BaseProfile(url: url))
        } catch {
            print("✗ base \(baseName): \(error)")
            failures += looks.count * max(strengths.count, 1)
            continue
        }
        for source in looks {
            let lookName = source.name
            let look: HaldCLUT
            do { look = try source.load() } catch {
                print("✗ look \(lookName): \(error)")
                failures += max(strengths.count, 1)
                continue
            }
            let gamut = requestedGamut ?? ProfileComposer.defaultGamut(for: look)
            let gamutSuffix = gamut == ProfileComposer.defaultGamut(for: look) ? "" : " \(gamut.rawValue)"
            for strength in strengths.isEmpty ? [100] : strengths {
                let variant = base.info.variant.isEmpty ? "" : " \(base.info.variant)"
                let gridSuffix = (grid.map { $0 == ProfileComposer.defaultGridPoints ? "" : " g\($0)" } ?? "")
                    + (resampling == .trilinear ? "" : " tet")
                let name = safeFileName("\(base.info.cameraPrefix)-GF \(lookName)\(variant) \(strength)\(gamutSuffix)\(gridSuffix)")
                let destination = outDir.appending(path: name + ".icm")
                guard producedNames.insert(name).inserted else {
                    print("✗ \(name): another job in this batch has the same name (same file name in two look folders?)")
                    failures += 1
                    continue
                }
                do {
                    let credit = source.credit
                    let result = try ProfileComposer.compose(
                        base: base.profile, look: look, strengthPercent: strength, gamut: gamut, gridPoints: grid,
                        resampling: resampling, description: name, lookCredit: credit)
                    try ColorSyncValidator.validate(result.bytes)
                    try Data(result.bytes).write(to: destination, options: arguments.has("--force") ? .atomic : .withoutOverwriting)
                    let report = result.report
                    print("✓ \(name).icm  (\(report.gamut.rawValue): \(report.outOfGamutNodes)/\(report.nodes) nodes outside sRGB, "
                        + "\(report.clampedLabCodes) Lab codes clamped in \(report.nodesWithClampedCodes) nodes)")
                } catch {
                    let reason = (error as NSError).code == NSFileWriteFileExistsError ? "exists (use --force)" : "\(error)"
                    print("✗ \(name): \(reason)")
                    failures += 1
                }
            }
        }
    }
    print("\(jobCount - failures) succeeded, \(failures) failed")
    return failures
}

func gridArgument(_ arguments: Arguments) throws -> Int? {
    try arguments.single("--grid").map { value in
        guard let grid = Int(value), (2...ProfileComposer.maxGridPoints).contains(grid) else {
            throw UsageError(description: "grid must be 2...\(ProfileComposer.maxGridPoints)")
        }
        return grid
    }
}

func resamplingArgument(_ arguments: Arguments) throws -> CLUTResampling {
    try arguments.single("--resample").map { value in
        guard let resampling = CLUTResampling(rawValue: value) else { throw UsageError(description: "resample must be trilinear or tetrahedral") }
        return resampling
    } ?? .trilinear
}

/// Off-grid accuracy: the look applied to the native profile's output vs the baked profile, both via ColorSync.
func measure(_ arguments: Arguments) throws {
    let looks = try lookSources(arguments.list("--look")).map { (name: $0.name, hald: try $0.load()) }
    let strengths = arguments.list("--strength").compactMap(Int.init)
    let gamuts = arguments.list("--gamut").compactMap(GamutPolicy.init(rawValue:))
    let grid = try gridArgument(arguments), resampling = try resamplingArgument(arguments)
    let samples = Accuracy.cameraSamples(count: arguments.single("--samples").flatMap(Int.init) ?? 100_000,
                                         seed: arguments.single("--seed").flatMap(UInt64.init) ?? 1)
    func row(_ label: String, _ stats: Accuracy.Stats) -> String {
        String(format: "    %-12@ n=%-7d mean %.3f  median %.3f  p95 %.3f  p99 %.3f  max %.3f",
               label as NSString, stats.count, stats.mean, stats.median, stats.p95, stats.p99, stats.max)
    }
    print("ΔE00, direct look on native profile vs baked profile, \(samples.count) camera RGB samples")
    for baseName in arguments.list("--base") {
        let base = try ICCProfile(contentsOf: try baseURL(baseName, arguments))
        for look in looks {
            for gamut in gamuts.isEmpty ? [ProfileComposer.defaultGamut(for: look.hald)] : gamuts {
                for strength in strengths.isEmpty ? [100] : strengths {
                    let baked = try ProfileComposer.compose(base: base, look: look.hald, strengthPercent: strength, gamut: gamut, gridPoints: grid, resampling: resampling,
                                                            description: "measure", lookCredit: "measure").bytes
                    let results = try Accuracy.measure(native: base, baked: baked, look: look.hald, strengthPercent: strength,
                                                       gamut: gamut, cameraRGB: samples)
                    print("\n\(baseName) · \(look.name) · \(strength)% · \(gamut.rawValue) · grid \(grid.map { "\($0) \(resampling.rawValue)" } ?? "base")")
                    print(row("all", Accuracy.Stats(results.map(\.deltaE00))))
                    print(row("in sRGB", Accuracy.Stats(results.filter(\.inGamut).map(\.deltaE00))))
                    print(row("out of sRGB", Accuracy.Stats(results.filter { !$0.inGamut }.map(\.deltaE00))))
                    print(row("gray ramp", Accuracy.Stats(results.prefix(256).map(\.deltaE00))))
                    for worst in results.sorted(by: { $0.deltaE00 > $1.deltaE00 }).prefix(3) {
                        let f = { (v: SIMD3<Double>) in String(format: "(%.3f, %.3f, %.3f)", v.x, v.y, v.z) }
                        print("    worst ΔE \(String(format: "%.2f", worst.deltaE00)) at rgb \(f(worst.cameraRGB)): direct \(f(worst.direct)) baked \(f(worst.baked))")
                    }
                }
            }
        }
    }
}

/// Capture One exports: Hald applied to the native export vs each export through a baked profile.
func compare(_ arguments: Arguments) throws {
    guard let nativePath = arguments.single("--native"), let lookPath = arguments.single("--look"), !arguments.list("--baked").isEmpty else {
        throw UsageError(description: "compare needs --native, --look and --baked")
    }
    let look = try lookSources([lookPath])[0].load()
    let native = try ExportComparison.readImage(URL(filePath: nativePath))
    print("reference: \(lookPath) applied to \(nativePath) (\(native.width)x\(native.height), \(native.colorSpaceName))")
    for bakedPath in arguments.list("--baked") {
        let bakedURL = URL(filePath: bakedPath)
        let baked = try ExportComparison.readImage(bakedURL)
        let result = try ExportComparison.compare(
            native: native, baked: baked, look: look, strengthPercent: arguments.single("--strength").flatMap(Int.init) ?? 100)
        print("\n\(bakedURL.lastPathComponent) (\(baked.colorSpaceName)), ΔE00 vs reference")
        for (label, stats) in [("all", result.all), ("shadows", result.shadows), ("midtones", result.midtones), ("highlights", result.highlights)] {
            print(String(format: "    %-11@ %5.1f%%  mean %.2f  median %.2f  p95 %.2f  p99 %.2f  max %.2f", label as NSString,
                         100 * Double(stats.count) / Double(result.all.count), stats.mean, stats.median, stats.p95, stats.p99, stats.max))
        }
        if let folder = arguments.single("--heatmap") {
            let url = URL(filePath: folder).appending(path: bakedURL.deletingPathExtension().lastPathComponent + " ΔE.png")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try ExportComparison.writeHeatmap(result, to: url)
            print("    heatmap (black 0 → white ≥10 ΔE00): \(url.path)")
        }
    }
}

let args = CommandLine.arguments
do {
    let command = args.count > 1 ? args[1] : "help"
    let arguments = Arguments(args.dropFirst(2), switches: ["--all", "--force"])
    switch command {
    case "scan": try scan(arguments)
    case "inspect": try inspect(arguments)
    case "measure": try measure(arguments)
    case "compare": try compare(arguments)
    case "compose": if try compose(arguments) > 0 { exit(1) }
    default:
        print(usage)
        exit(command == "help" || command == "--help" ? 0 : 2)
    }
} catch let error as UsageError {
    print("error: \(error)\n\n\(usage)")
    exit(2)
} catch {
    print("error: \(error)")
    exit(1)
}
