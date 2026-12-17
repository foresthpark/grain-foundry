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
            return groupByCategory ? "\(maker) · \(stock.category.replacingOccurrences(of: "-and-", with: " & "))" : maker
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
        LazyVGrid(columns: [GridItem(.adaptive(minimum: model.frameWidth, maximum: model.frameWidth * 1.3), spacing: 24, alignment: .top)],
                  alignment: .leading, spacing: 28) {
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
        .padding(.horizontal, 32)
        .padding(.bottom, 32)
    }
}

/// "Kodak  24 · 3 selected   [Select All]": the maker's name and a one-click way to take or drop all of its looks.
private struct MakerSectionHeader: View {
    let title: String
    let stocks: [FilmStock]
    let model: FoundryModel

    private var selected: Int { model.selectedCount(in: stocks) }
    private var isAllSelected: Bool { model.allSelected(stocks) }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title.uppercased())
                .font(Theme.sectionTitleFont)
                .tracking(1.6)
            Text(selected == 0 ? "\(stocks.count)" : "\(selected)/\(stocks.count)")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(selected == 0 ? Color.secondary : Theme.ember)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(selected == 0 ? Color.white.opacity(0.06) : Theme.ember.opacity(0.15)))
                .accessibilityLabel(selected == 0 ? "\(stocks.count) looks" : "\(selected) of \(stocks.count) selected")
            Rectangle().fill(.white.opacity(0.07)).frame(height: 1)
            Button(isAllSelected ? "Deselect All" : "Select All") {
                if isAllSelected { model.deselectAll(stocks) } else { model.selectAll(stocks) }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(isAllSelected ? Color.secondary : Theme.ember)
            .help(isAllSelected ? "Remove every \(title) look from the install" : "Add every \(title) look, all versions, to the install")
        }
        .padding(.top, 18)
        .padding(.bottom, 8)
    }
}
