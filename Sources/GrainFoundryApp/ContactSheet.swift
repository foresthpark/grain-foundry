import SwiftUI

/// Film looks laid out like a contact sheet, one section per film maker.
struct ContactSheet: View {
    let stocks: [FilmStock]
    /// Search results mix color and black & white, so their sections name both.
    let groupByCategory: Bool
    let model: FoundryModel
    let compare: (FilmStock) -> Void

    private var sections: [(title: String, stocks: [FilmStock])] {
        let titled = Dictionary(grouping: stocks) { stock in
            let maker = stock.brand.isEmpty ? "Other" : stock.brand
            return groupByCategory ? "\(maker), \(stock.category.replacingOccurrences(of: "-and-", with: " & "))" : maker
        }
        return titled.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { ($0, titled[$0]!) }
    }

    var body: some View {
        if let error = model.previewError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28)
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: model.frameWidth, maximum: model.frameWidth * 1.3), spacing: 20, alignment: .top)],
                  alignment: .leading, spacing: 22, pinnedViews: .sectionHeaders) {
            ForEach(sections, id: \.title) { section in
                Section {
                    ForEach(section.stocks) { stock in
                        FilmStockCard(stock: stock, model: model) { compare(stock) }
                    }
                } header: {
                    MakerSectionHeader(title: section.title, stocks: section.stocks, model: model)
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 28)
    }
}

/// "Kodak  3 of 24 selected   Select All": the maker's name and a one-click way to take or drop all of its looks.
private struct MakerSectionHeader: View {
    let title: String
    let stocks: [FilmStock]
    let model: FoundryModel

    private var selected: Int { model.selectedCount(in: stocks) }
    private var isAllSelected: Bool { model.allSelected(stocks) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(.system(size: 20, weight: .bold))
            Text(selected == 0 ? "\(stocks.count)" : "\(selected) of \(stocks.count) selected")
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer()
            Button(isAllSelected ? "Deselect All" : "Select All") {
                if isAllSelected { model.deselectAll(stocks) } else { model.selectAll(stocks) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help(isAllSelected ? "Remove every \(title) look from the install" : "Add every \(title) look, all versions, to the install")
        }
        .padding(.vertical, 10)
        // Pinned while scrolling: a bar in the canvas color so frames slide under it, as in Photos.
        .background { Theme.canvas.padding(.horizontal, -28) }
    }
}
