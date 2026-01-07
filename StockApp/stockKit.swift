// StockKit.swift
// A Swift framework for fetching and managing stock data

import Foundation
import Combine

// MARK: - Models

/// Represents a single stock in the portfolio
public struct Stock: Identifiable, Codable {
    public let id = UUID()
    public let ticker: String
    public let shares: Double
    
    public init(ticker: String, shares: Double) {
        self.ticker = ticker
        self.shares = shares
    }
}

/// Stock price data point
public struct StockPrice: Identifiable, Codable {
    public let id = UUID()
    public let date: Date
    public let open: Double
    public let high: Double
    public let low: Double
    public let close: Double
    public let adjClose: Double
    public let volume: Int64
    
    public init(date: Date, open: Double, high: Double, low: Double, close: Double, adjClose: Double, volume: Int64) {
        self.date = date
        self.open = open
        self.high = high
        self.low = low
        self.close = close
        self.adjClose = adjClose
        self.volume = volume
    }
    
    enum CodingKeys: String, CodingKey {
        case date, open, high, low, close, adjClose = "adjclose", volume
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decode(Date.self, forKey: .date)
        open = try container.decode(Double.self, forKey: .open)
        high = try container.decode(Double.self, forKey: .high)
        low = try container.decode(Double.self, forKey: .low)
        close = try container.decode(Double.self, forKey: .close)
        adjClose = try container.decode(Double.self, forKey: .adjClose)
        volume = try container.decode(Int64.self, forKey: .volume)
    }
}

/// Current stock quote
public struct StockQuote: Codable {
    public let ticker: String
    public let currentPrice: Double
    public let change: Double
    public let changePercent: Double
    public let previousClose: Double
    public let marketCap: Double?
    public let name: String
    
    public var changeColor: String {
        return change >= 0 ? "green" : "red"
    }
}

/// Stock statistics
public struct StockStats {
    public let volatility: Double
    public let returns: Double
    public let beta: Double?
    
    public init(volatility: Double, returns: Double, beta: Double? = nil) {
        self.volatility = volatility
        self.returns = returns
        self.beta = beta
    }
}

// MARK: - Stock Service

public class StockService {
    public static let shared = StockService()
    
    private let baseURL = "https://query1.finance.yahoo.com/v8/finance"
    private let session: URLSession
    
    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36",
            "Accept": "application/json",
            "Accept-Language": "en-US,en;q=0.9"
        ]
        self.session = URLSession(configuration: config)
    }
    
    /// Fetch historical stock data
    public func fetchHistoricalData(
        ticker: String,
        startDate: Date,
        endDate: Date
    ) async throws -> [StockPrice] {
        let start = Int(startDate.timeIntervalSince1970)
        let end = Int(endDate.timeIntervalSince1970)
        
        // Use chart API instead of CSV download - more reliable
        let urlString = "https://query2.finance.yahoo.com/v8/finance/chart/\(ticker)?period1=\(start)&period2=\(end)&interval=1d"
        
        print("📊 Fetching historical data for \(ticker)")
        print("🔗 URL: \(urlString)")
        
        guard let url = URL(string: urlString) else {
            throw StockError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36", forHTTPHeaderField: "User-Agent")
        
        let (data, response) = try await session.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw StockError.invalidResponse
        }
        
        print("📊 Historical data status: \(httpResponse.statusCode)")
        
        guard httpResponse.statusCode == 200 else {
            if let responseString = String(data: data, encoding: .utf8) {
                print("Response: \(responseString.prefix(500))")
            }
            throw StockError.invalidResponse
        }
        
        let prices = try parseHistoricalChartData(data)
        print("✅ Loaded \(prices.count) historical data points")
        return prices
    }
    
    /// Fetch current quote for a ticker
    public func fetchQuote(ticker: String) async throws -> StockQuote {
        // Try Yahoo Finance v8 API first
        let urlString = "https://query2.finance.yahoo.com/v8/finance/chart/\(ticker)?interval=1d&range=1d"
        
        print("📡 Fetching quote for \(ticker)")
        print("🔗 URL: \(urlString)")
        
        guard let url = URL(string: urlString) else {
            print("❌ Invalid URL")
            throw StockError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        
        do {
            let (data, response) = try await session.data(for: request)
            
            print("✅ Received response")
            
            guard let httpResponse = response as? HTTPURLResponse else {
                print("❌ Not an HTTP response")
                throw StockError.invalidResponse
            }
            
            print("📊 Status code: \(httpResponse.statusCode)")
            
            if httpResponse.statusCode == 200 {
                let quote = try parseChartData(data, ticker: ticker)
                print("✅ Successfully parsed quote: $\(quote.currentPrice)")
                return quote
            } else {
                print("❌ Bad status code: \(httpResponse.statusCode)")
                if let responseString = String(data: data, encoding: .utf8) {
                    print("Response: \(responseString.prefix(200))")
                }
                throw StockError.invalidResponse
            }
        } catch {
            print("❌ Error fetching quote: \(error)")
            throw StockError.networkError(error)
        }
    }
    
    /// Fetch multiple quotes at once
    public func fetchQuotes(tickers: [String]) async throws -> [StockQuote] {
        // Fetch quotes individually for better reliability
        var quotes: [StockQuote] = []
        
        for ticker in tickers {
            do {
                let quote = try await fetchQuote(ticker: ticker)
                quotes.append(quote)
            } catch {
                print("⚠️ Failed to fetch \(ticker): \(error)")
                // Continue with other tickers
            }
        }
        
        return quotes
    }
    
    // MARK: - Analytics
    
    /// Calculate annualized volatility
    public func calculateVolatility(prices: [StockPrice]) -> Double {
        let returns = calculateReturns(prices: prices)
        let variance = returns.reduce(0.0) { $0 + pow($1, 2) } / Double(returns.count)
        let stdDev = sqrt(variance)
        return stdDev * sqrt(252) * 100 // Annualized
    }
    
    /// Calculate cumulative returns
    public func calculateCumulativeReturns(prices: [StockPrice]) -> Double {
        guard let first = prices.first?.adjClose,
              let last = prices.last?.adjClose else {
            return 0.0
        }
        return ((last - first) / first) * 100
    }
    
    /// Calculate daily returns
    private func calculateReturns(prices: [StockPrice]) -> [Double] {
        var returns: [Double] = []
        for i in 1..<prices.count {
            let prevPrice = prices[i-1].adjClose
            let currPrice = prices[i].adjClose
            let dailyReturn = (currPrice - prevPrice) / prevPrice
            returns.append(dailyReturn)
        }
        return returns
    }
    
    // MARK: - Parsing
    
    /// Parse chart data response
    private func parseChartData(_ data: Data, ticker: String) throws -> StockQuote {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chart = json["chart"] as? [String: Any],
              let result = chart["result"] as? [[String: Any]],
              let firstResult = result.first,
              let meta = firstResult["meta"] as? [String: Any] else {
            print("Failed to parse chart structure")
            throw StockError.parsingFailed
        }
        
        let currentPrice = meta["regularMarketPrice"] as? Double ?? 0.0
        let previousClose = meta["chartPreviousClose"] as? Double ?? 0.0
        let change = currentPrice - previousClose
        let changePercent = (change / previousClose) * 100
        let name = meta["longName"] as? String ?? ticker
        
        print("📈 Parsed: \(name) - $\(currentPrice)")
        
        return StockQuote(
            ticker: ticker,
            currentPrice: currentPrice,
            change: change,
            changePercent: changePercent,
            previousClose: previousClose,
            marketCap: nil,
            name: name
        )
    }
    
    /// Parse historical chart data from JSON
    private func parseHistoricalChartData(_ data: Data) throws -> [StockPrice] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chart = json["chart"] as? [String: Any],
              let result = chart["result"] as? [[String: Any]],
              let firstResult = result.first else {
            print("Failed to parse chart structure")
            throw StockError.parsingFailed
        }
        
        // Get timestamps
        guard let timestamps = firstResult["timestamp"] as? [Int] else {
            print("No timestamps found")
            throw StockError.parsingFailed
        }
        
        // Get indicators
        guard let indicators = firstResult["indicators"] as? [String: Any],
              let quote = indicators["quote"] as? [[String: Any]],
              let quoteData = quote.first else {
            print("No quote data found")
            throw StockError.parsingFailed
        }
        
        // Extract price arrays
        let opens = quoteData["open"] as? [Double?] ?? []
        let highs = quoteData["high"] as? [Double?] ?? []
        let lows = quoteData["low"] as? [Double?] ?? []
        let closes = quoteData["close"] as? [Double?] ?? []
        let volumes = quoteData["volume"] as? [Int64?] ?? []
        
        // Get adjusted close if available
        var adjCloses: [Double?] = closes
        if let adjclose = indicators["adjclose"] as? [[String: Any]],
           let adjcloseData = adjclose.first,
           let adjcloseValues = adjcloseData["adjclose"] as? [Double?] {
            adjCloses = adjcloseValues
        }
        
        // Build array of StockPrice objects
        var prices: [StockPrice] = []
        
        for i in 0..<timestamps.count {
            // Safely get values at index i, skip if any are nil
            guard i < opens.count,
                  i < highs.count,
                  i < lows.count,
                  i < closes.count,
                  i < adjCloses.count,
                  i < volumes.count,
                  let open = opens[i],
                  let high = highs[i],
                  let low = lows[i],
                  let close = closes[i],
                  let adjClose = adjCloses[i],
                  let volume = volumes[i] else {
                continue
            }
            
            let date = Date(timeIntervalSince1970: TimeInterval(timestamps[i]))
            
            let price = StockPrice(
                date: date,
                open: open,
                high: high,
                low: low,
                close: close,
                adjClose: adjClose,
                volume: volume
            )
            prices.append(price)
        }
        
        return prices
    }
}

// MARK: - Errors

public enum StockError: LocalizedError {
    case invalidURL
    case invalidResponse
    case parsingFailed
    case networkError(Error)
    
    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid URL"
        case .invalidResponse:
            return "Invalid response from server"
        case .parsingFailed:
            return "Failed to parse data"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        }
    }
}

// MARK: - Portfolio Manager

import Combine

public class PortfolioManager: ObservableObject {
    @Published public var stocks: [Stock] = []
    
    public static let shared = PortfolioManager()
    
    public init() {
        loadPortfolio()
    }
    
    public func addStock(_ stock: Stock) {
        stocks.append(stock)
        savePortfolio()
    }
    
    public func removeStock(at index: Int) {
        stocks.remove(at: index)
        savePortfolio()
    }
    
    public func updateStock(at index: Int, shares: Double) {
        stocks[index] = Stock(ticker: stocks[index].ticker, shares: shares)
        savePortfolio()
    }
    
    private func savePortfolio() {
        if let encoded = try? JSONEncoder().encode(stocks) {
            UserDefaults.standard.set(encoded, forKey: "portfolio")
        }
    }
    
    private func loadPortfolio() {
        if let data = UserDefaults.standard.data(forKey: "portfolio"),
           let decoded = try? JSONDecoder().decode([Stock].self, from: data) {
            stocks = decoded
        }
    }
}
