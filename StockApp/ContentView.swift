// ContentView.swift
// Main app interface

import SwiftUI
import Charts

// MARK: - Main View

struct ContentView: View {
    @StateObject private var portfolioManager = PortfolioManager.shared
    @State private var showingAddStock = false
    @State private var quotes: [String: StockQuote] = [:]
    @State private var isLoading = false
    
    var body: some View {
        NavigationView {
            List {
                if portfolioManager.stocks.isEmpty {
                    VStack(spacing: 20) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                        Text("No stocks in portfolio")
                            .font(.headline)
                            .foregroundColor(.gray)
                        Text("Tap + to add your first stock")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                } else {
                    ForEach(portfolioManager.stocks) { stock in
                        NavigationLink(destination: StockDetailView(stock: stock)) {
                            StockRow(
                                stock: stock,
                                quote: quotes[stock.ticker]
                            )
                        }
                    }
                    .onDelete(perform: deleteStock)
                }
            }
            .navigationTitle("Portfolio")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingAddStock = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                
                ToolbarItem(placement: .navigationBarLeading) {
                    if isLoading {
                        ProgressView()
                    }
                }
            }
            .sheet(isPresented: $showingAddStock) {
                AddStockView()
            }
            .refreshable {
                await loadQuotes()
            }
            .task {
                await loadQuotes()
            }
        }
    }
    
    private func deleteStock(at offsets: IndexSet) {
        offsets.forEach { index in
            portfolioManager.removeStock(at: index)
        }
    }
    
    private func loadQuotes() async {
        guard !portfolioManager.stocks.isEmpty else { return }
        
        isLoading = true
        defer { isLoading = false }
        
        let tickers = portfolioManager.stocks.map { $0.ticker }
        
        do {
            let fetchedQuotes = try await StockService.shared.fetchQuotes(tickers: tickers)
            await MainActor.run {
                for quote in fetchedQuotes {
                    quotes[quote.ticker] = quote
                }
            }
        } catch {
            print("Error loading quotes: \(error)")
        }
    }
}

// MARK: - Stock Row

struct StockRow: View {
    let stock: Stock
    let quote: StockQuote?
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(stock.ticker)
                    .font(.headline)
                
                if let quote = quote {
                    Text(quote.name)
                        .font(.caption)
                        .foregroundColor(.gray)
                }
                
                Text("\(stock.shares, specifier: "%.2f") shares")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            if let quote = quote {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("$\(quote.currentPrice, specifier: "%.2f")")
                        .font(.headline)
                    
                    HStack(spacing: 4) {
                        Image(systemName: quote.change >= 0 ? "arrow.up.right" : "arrow.down.right")
                        Text("\(quote.changePercent, specifier: "%.2f")%")
                    }
                    .font(.caption)
                    .foregroundColor(quote.change >= 0 ? .green : .red)
                }
            } else {
                ProgressView()
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Add Stock View

struct AddStockView: View {
    @Environment(\.dismiss) var dismiss
    @StateObject private var portfolioManager = PortfolioManager.shared
    
    @State private var ticker = ""
    @State private var shares = ""
    @State private var isValidating = false
    @State private var errorMessage: String?
    @State private var searchResults: [TickerSuggestion] = []
    @State private var showingSuggestions = false
    
    // Popular tickers for suggestions
    let popularTickers: [TickerSuggestion] = [
        TickerSuggestion(symbol: "AAPL", name: "Apple Inc."),
        TickerSuggestion(symbol: "MSFT", name: "Microsoft Corporation"),
        TickerSuggestion(symbol: "GOOGL", name: "Alphabet Inc."),
        TickerSuggestion(symbol: "AMZN", name: "Amazon.com Inc."),
        TickerSuggestion(symbol: "TSLA", name: "Tesla, Inc."),
        TickerSuggestion(symbol: "META", name: "Meta Platforms Inc."),
        TickerSuggestion(symbol: "NVDA", name: "NVIDIA Corporation"),
        TickerSuggestion(symbol: "JPM", name: "JPMorgan Chase & Co."),
        TickerSuggestion(symbol: "V", name: "Visa Inc."),
        TickerSuggestion(symbol: "WMT", name: "Walmart Inc."),
        TickerSuggestion(symbol: "DIS", name: "The Walt Disney Company"),
        TickerSuggestion(symbol: "NFLX", name: "Netflix Inc."),
        TickerSuggestion(symbol: "BA", name: "The Boeing Company"),
        TickerSuggestion(symbol: "INTC", name: "Intel Corporation"),
        TickerSuggestion(symbol: "AMD", name: "Advanced Micro Devices"),
        TickerSuggestion(symbol: "^GSPC", name: "S&P 500 Index"),
        TickerSuggestion(symbol: "^DJI", name: "Dow Jones Industrial Average"),
        TickerSuggestion(symbol: "^IXIC", name: "NASDAQ Composite")
    ]
    
    var body: some View {
        NavigationView {
            ZStack {
                Form {
                    Section {
                        VStack(alignment: .leading, spacing: 0) {
                            TextField("Ticker Symbol (e.g., AAPL)", text: $ticker)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .onChange(of: ticker) { newValue in
                                    updateSuggestions(for: newValue)
                                }
                            
                            // Suggestions dropdown
                            if showingSuggestions && !searchResults.isEmpty {
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(searchResults) { suggestion in
                                        Button {
                                            selectTicker(suggestion)
                                        } label: {
                                            HStack {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(suggestion.symbol)
                                                        .font(.headline)
                                                        .foregroundColor(.primary)
                                                    Text(suggestion.name)
                                                        .font(.caption)
                                                        .foregroundColor(.gray)
                                                }
                                                Spacer()
                                            }
                                            .padding(.vertical, 8)
                                            .padding(.horizontal, 12)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        
                                        if suggestion.id != searchResults.last?.id {
                                            Divider()
                                        }
                                    }
                                }
                                .background(Color(.systemBackground))
                                .cornerRadius(8)
                                .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
                                .padding(.top, 4)
                            }
                        }
                        
                        TextField("Number of Shares", text: $shares)
                            .keyboardType(.decimalPad)
                    }
                    
                    if ticker.isEmpty {
                        Section(header: Text("Popular Tickers")) {
                            ForEach(popularTickers.prefix(6)) { suggestion in
                                Button {
                                    selectTicker(suggestion)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(suggestion.symbol)
                                                .font(.headline)
                                                .foregroundColor(.primary)
                                            Text(suggestion.name)
                                                .font(.caption)
                                                .foregroundColor(.gray)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                }
                            }
                        }
                    }
                    
                    if let error = errorMessage {
                        Section {
                            Text(error)
                                .foregroundColor(.red)
                                .font(.caption)
                        }
                    }
                    
                    Section {
                        Button("Add Stock") {
                            Task {
                                await addStock()
                            }
                        }
                        .disabled(ticker.isEmpty || shares.isEmpty || isValidating)
                    }
                }
                .navigationTitle("Add Stock")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            dismiss()
                        }
                    }
                }
                
                // Tap outside to dismiss suggestions
                if showingSuggestions {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            showingSuggestions = false
                        }
                }
            }
        }
    }
    
    private func updateSuggestions(for query: String) {
        if query.isEmpty {
            searchResults = []
            showingSuggestions = false
            return
        }
        
        let filtered = popularTickers.filter { suggestion in
            suggestion.symbol.localizedCaseInsensitiveContains(query) ||
            suggestion.name.localizedCaseInsensitiveContains(query)
        }
        
        searchResults = Array(filtered.prefix(5))
        showingSuggestions = !searchResults.isEmpty
    }
    
    private func selectTicker(_ suggestion: TickerSuggestion) {
        ticker = suggestion.symbol
        showingSuggestions = false
    }
    
    private func addStock() async {
        guard let sharesValue = Double(shares) else {
            errorMessage = "Invalid number of shares"
            return
        }
        
        isValidating = true
        errorMessage = nil
        
        
        do {
            // Validate ticker by fetching quote
            let quote = try await StockService.shared.fetchQuote(ticker: ticker.uppercased())
            
            await MainActor.run {
                let stock = Stock(ticker: ticker.uppercased(), shares: sharesValue)
                portfolioManager.addStock(stock)
                print("Stock added to portfolio")
                dismiss()
            }
        } catch {
            print("Failed to add stock: \(error)")
            await MainActor.run {
                errorMessage = "Error: \(error.localizedDescription)"
                isValidating = false
            }
        }
    }
}

// MARK: - Ticker Suggestion Model

struct TickerSuggestion: Identifiable {
    let id = UUID()
    let symbol: String
    let name: String
}

// MARK: - Stock Detail View

struct StockDetailView: View {
    let stock: Stock
    
    @State private var historicalData: [StockPrice] = []
    @State private var quote: StockQuote?
    @State private var isLoading = false
    @State private var timeRange: TimeRange = .oneMonth
    @State private var stats: StockStats?
    
    enum TimeRange: String, CaseIterable {
        case oneWeek = "1W"
        case oneMonth = "1M"
        case threeMonths = "3M"
        case sixMonths = "6M"
        case oneYear = "1Y"
        
        var days: Int {
            switch self {
            case .oneWeek: return 7
            case .oneMonth: return 30
            case .threeMonths: return 90
            case .sixMonths: return 180
            case .oneYear: return 365
            }
        }
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Current Price Card
                if let quote = quote {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(quote.name)
                            .font(.title2)
                            .bold()
                        
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("$\(quote.currentPrice, specifier: "%.2f")")
                                .font(.system(size: 40, weight: .bold))
                            
                            HStack(spacing: 4) {
                                Image(systemName: quote.change >= 0 ? "arrow.up.right" : "arrow.down.right")
                                Text("$\(abs(quote.change), specifier: "%.2f") (\(quote.changePercent, specifier: "%.2f")%)")
                            }
                            .foregroundColor(quote.change >= 0 ? .green : .red)
                            .font(.headline)
                        }
                        
                        HStack {
                            Text("Shares: \(stock.shares, specifier: "%.2f")")
                            Spacer()
                            Text("Value: $\(stock.shares * quote.currentPrice, specifier: "%.2f")")
                        }
                        .font(.subheadline)
                        .foregroundColor(.gray)
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                }
                
                // Time Range Picker
                Picker("Time Range", selection: $timeRange) {
                    ForEach(TimeRange.allCases, id: \.self) { range in
                        Text(range.rawValue).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: timeRange) { _ in
                    Task {
                        await loadData()
                    }
                }
                
                // Chart
                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .frame(height: 300)
                } else if !historicalData.isEmpty {
                    Chart(historicalData) { price in
                        LineMark(
                            x: .value("Date", price.date),
                            y: .value("Price", price.adjClose)
                        )
                        .foregroundStyle(.blue)
                        
                        AreaMark(
                            x: .value("Date", price.date),
                            y: .value("Price", price.adjClose)
                        )
                        .foregroundStyle(.blue.opacity(0.1))
                    }
                    .frame(height: 300)
                    .chartYAxis {
                        AxisMarks(position: .trailing)
                    }
                }
                
                // Statistics
                if let stats = stats {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Statistics")
                            .font(.headline)
                        
                        HStack {
                            StatItem(title: "Return", value: String(format: "%.2f%%", stats.returns))
                            Spacer()
                            StatItem(title: "Volatility", value: String(format: "%.2f%%", stats.volatility))
                        }
                        
                        if let beta = stats.beta {
                            StatItem(title: "Beta", value: String(format: "%.2f", beta))
                        }
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                }
            }
            .padding()
        }
        .navigationTitle(stock.ticker)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadData()
        }
        .refreshable {
            await loadData()
        }
    }
    
    private func loadData() async {
        isLoading = true
        defer { isLoading = false }
        
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -timeRange.days, to: endDate)!
        
        async let quoteTask = StockService.shared.fetchQuote(ticker: stock.ticker)
        async let historyTask = StockService.shared.fetchHistoricalData(
            ticker: stock.ticker,
            startDate: startDate,
            endDate: endDate
        )
        
        do {
            let (fetchedQuote, fetchedHistory) = try await (quoteTask, historyTask)
            
            await MainActor.run {
                quote = fetchedQuote
                historicalData = fetchedHistory
                let volatility = StockService.shared.calculateVolatility(prices: fetchedHistory)
                let returns = StockService.shared.calculateCumulativeReturns(prices: fetchedHistory)
                stats = StockStats(volatility: volatility, returns: returns)
            }
        } catch {
            print("Error loading data: \(error)")
        }
    }
}

// MARK: - Stat Item

struct StatItem: View {
    let title: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(.gray)
            Text(value)
                .font(.title3)
                .bold()
        }
    }
}

