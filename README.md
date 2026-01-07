# Stock Portfolio App

A simple iOS stock portfolio tracker built with SwiftUI that lets you monitor your investments in real-time.

## Features

- **Portfolio Management**: Add and track multiple stocks
- **Real-time Quotes**: View current prices and daily changes
- **Historical Charts**: Visualize price trends over different time periods (1W, 1M, 3M, 6M, 1Y)
- **Statistics**: Track returns, volatility, and other key metrics
- **Stock Search**: Quick access to popular tickers with autocomplete suggestions

## Requirements

- iOS 16.0+
- Xcode 14.0+
- Swift 5.7+

## Installation

1. Clone the repository
2. Open `StockApp.xcodeproj` in Xcode
3. Build and run on your device or simulator

## Usage

- Tap the **+** button to add a stock to your portfolio
- Enter a ticker symbol (e.g., AAPL, MSFT) and number of shares
- Tap on any stock to view detailed information and charts
- Pull down to refresh prices
- Swipe left on a stock to delete it

## Data Source

Stock data is fetched from Yahoo Finance API.

## License

This project is for educational purposes.
