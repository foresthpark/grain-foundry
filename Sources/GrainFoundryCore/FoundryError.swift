public enum FoundryError: Error, Equatable, CustomStringConvertible {
    case invalidHald(String)
    case unsupportedLUT(String)
    case invalidICC(String)
    case unsupportedICC(String)
    case invalidStrength(Int)
    case validationFailed(String)
    case captureOneNotFound

    public var code: String {
        switch self {
        case .invalidHald: "INVALID_HALD"
        case .unsupportedLUT: "UNSUPPORTED_LUT"
        case .invalidICC: "INVALID_ICC"
        case .unsupportedICC: "UNSUPPORTED_ICC"
        case .invalidStrength: "INVALID_STRENGTH"
        case .validationFailed: "VALIDATION_FAILED"
        case .captureOneNotFound: "C1_NOT_FOUND"
        }
    }

    public var description: String {
        switch self {
        case .invalidHald(let reason), .unsupportedLUT(let reason), .invalidICC(let reason),
             .unsupportedICC(let reason), .validationFailed(let reason):
            "\(code): \(reason)"
        case .invalidStrength(let value): "\(code): \(value) is outside 0...100"
        case .captureOneNotFound: "\(code): no Capture One installation found; pass --app or a base ICC path"
        }
    }
}
