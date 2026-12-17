import GrainFoundryCore

/// A camera as Capture One groups it: every base profile sharing the file-name prefix before the first `-`.
struct Camera: Identifiable, Hashable {
    let prefix: String
    let brand: String
    let model: String
    var id: String { prefix }

    // Capture One prefixes start with the maker, spelled its own way ("Omds", "PhaseOne", "Fuji").
    private static let makers: [(prefix: String, brand: String)] = [
        ("PhaseOne", "Phase One"), ("Phase One", "Phase One"), ("Canon", "Canon"), ("Sony", "Sony"), ("Nikon", "Nikon"),
        ("Panasonic", "Panasonic"), ("Fuji", "Fujifilm"), ("Olympus", "Olympus"), ("Omds", "OM System"), ("Leica", "Leica"),
        ("Pentax", "Pentax"), ("Samsung", "Samsung"), ("Ricoh", "Ricoh"), ("Leaf", "Leaf"), ("Mamiya", "Mamiya"),
        ("Minolta", "Minolta"), ("Sigma", "Sigma"), ("Epson", "Epson"), ("Hasselblad", "Hasselblad"), ("Apple", "Apple"),
        ("DxO", "DxO"), ("Zeiss", "Zeiss"),
    ]
    static let otherBrand = "Other"

    init(prefix: String) {
        self.prefix = prefix
        let maker = Self.makers.first { prefix.hasPrefix($0.prefix) && prefix.count > $0.prefix.count }
        brand = maker?.brand ?? Self.otherBrand
        let model = maker.map { String(prefix.dropFirst($0.prefix.count)) } ?? prefix
        self.model = model.trimmingCharacters(in: .whitespaces)
    }
}

/// Cameras of one maker, for a sidebar section.
struct CameraBrand: Identifiable {
    let name: String
    let cameras: [Camera]
    var id: String { name }

    /// Makers A–Z with "Other" last; models in Finder order.
    static func grouping(_ prefixes: some Sequence<String>) -> [CameraBrand] {
        Dictionary(grouping: prefixes.map(Camera.init(prefix:)), by: \.brand)
            .map { CameraBrand(name: $0.key, cameras: $0.value.sorted { $0.model.localizedStandardCompare($1.model) == .orderedAscending }) }
            .sorted { ($0.name == Camera.otherBrand ? 1 : 0, $0.name) < ($1.name == Camera.otherBrand ? 1 : 0, $1.name) }
    }
}
