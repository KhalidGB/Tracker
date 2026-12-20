import Foundation
import SwiftUI
import WidgetKit

// Add this file to an iOS Widget Extension target in Xcode (iOS 17+).
// Weather data is provided by Open-Meteo; no API key is required.
struct CairoWeatherEntry: TimelineEntry {
    let date: Date
    let temperature: Int
    let high: Int
    let low: Int
    let code: Int
    let isUnavailable: Bool

    static let placeholder = CairoWeatherEntry(
        date: .now,
        temperature: 27,
        high: 30,
        low: 20,
        code: 1,
        isUnavailable: false
    )

    static let unavailable = CairoWeatherEntry(
        date: .now,
        temperature: 0,
        high: 0,
        low: 0,
        code: -1,
        isUnavailable: true
    )
}

struct CairoWeatherProvider: TimelineProvider {
    func placeholder(in context: Context) -> CairoWeatherEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (CairoWeatherEntry) -> Void) {
        guard !context.isPreview else {
            completion(.placeholder)
            return
        }

        Task {
            completion(await fetchEntry())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CairoWeatherEntry>) -> Void) {
        Task {
            let entry = await fetchEntry()
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(30 * 60))))
        }
    }

    private func fetchEntry() async -> CairoWeatherEntry {
        // Cairo coordinates. Open-Meteo returns Celsius and WMO weather codes.
        guard var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast") else {
            return .unavailable
        }
        components.queryItems = [
            URLQueryItem(name: "latitude", value: "30.0444"),
            URLQueryItem(name: "longitude", value: "31.2357"),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "forecast_days", value: "1"),
            URLQueryItem(name: "timezone", value: "Africa/Cairo")
        ]

        guard let url = components.url else { return .unavailable }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode) else {
                return .unavailable
            }

            let result = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
            guard let current = result.current,
                  let high = result.daily?.temperatureMax.first,
                  let low = result.daily?.temperatureMin.first else {
                return .unavailable
            }

            return CairoWeatherEntry(
                date: .now,
                temperature: Int(current.temperature.rounded()),
                high: Int(high.rounded()),
                low: Int(low.rounded()),
                code: current.weatherCode,
                isUnavailable: false
            )
        } catch {
            return .unavailable
        }
    }
}

private struct OpenMeteoResponse: Decodable {
    struct Current: Decodable {
        let temperature: Double
        let weatherCode: Int

        enum CodingKeys: String, CodingKey {
            case temperature = "temperature_2m"
            case weatherCode = "weather_code"
        }
    }

    struct Daily: Decodable {
        let temperatureMax: [Double]
        let temperatureMin: [Double]

        enum CodingKeys: String, CodingKey {
            case temperatureMax = "temperature_2m_max"
            case temperatureMin = "temperature_2m_min"
        }
    }

    let current: Current?
    let daily: Daily?
}

struct CairoWeatherWidgetView: View {
    let entry: CairoWeatherEntry
    @Environment(\.widgetFamily) private var family

    private var weather: (symbol: String, title: String, emoji: String) {
        switch entry.code {
        case 0: return ("sun.max.fill", "مشمس", "☀️")
        case 1, 2: return ("cloud.sun.fill", "غائم جزئياً", "🌤️")
        case 3: return ("cloud.fill", "غائم", "☁️")
        case 45, 48: return ("cloud.fog.fill", "شبورة", "🌫️")
        case 51...57: return ("cloud.drizzle.fill", "رذاذ", "🌦️")
        case 61...67: return ("cloud.rain.fill", "أمطار", "🌧️")
        case 71...77, 85...86: return ("cloud.snow.fill", "ثلج", "❄️")
        case 80...82: return ("cloud.heavyrain.fill", "زخات مطر", "🌧️")
        case 95...99: return ("cloud.bolt.rain.fill", "عواصف رعدية", "⛈️")
        default: return ("sun.max.fill", "طقس القاهرة", "🌞")
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.24, green: 0.16, blue: 0.61),
                    Color(red: 0.10, green: 0.48, blue: 0.72),
                    Color(red: 0.10, green: 0.65, blue: 0.62)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(.white.opacity(0.10))
                .frame(width: 150)
                .offset(x: 105, y: -65)
            Circle()
                .fill(.white.opacity(0.08))
                .frame(width: 100)
                .offset(x: -115, y: 75)

            content.padding(16)
        }
        .containerBackground(.clear, for: .widget)
        .environment(\.layoutDirection, .rightToLeft)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var content: some View {
        if entry.isUnavailable {
            VStack(alignment: .leading, spacing: 8) {
                Text("القاهرة").font(.headline.bold())
                Text("الطقس مش متاح دلوقتي").font(.caption)
                Text("هنحاول نحدّثه بعد شوية").font(.caption2).opacity(0.8)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if family == .systemSmall {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("القاهرة").font(.headline.bold())
                    Spacer()
                    Text(weather.emoji).font(.title2)
                }
                Text("\(entry.temperature)°")
                    .font(.system(size: 42, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(weather.title).font(.caption)
                Spacer(minLength: 4)
                Text("العظمى \(entry.high)°  ·  الصغرى \(entry.low)°")
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("القاهرة").font(.headline.bold())
                    Text(weather.title).font(.subheadline)
                    Text("العظمى \(entry.high)°  ·  الصغرى \(entry.low)°")
                        .font(.caption)
                }
                Spacer(minLength: 0)
                VStack(spacing: 0) {
                    Image(systemName: weather.symbol)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.yellow, .white)
                        .font(.system(size: 32))
                    Text("\(entry.temperature)°")
                        .font(.system(size: 40, weight: .semibold, design: .rounded))
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

@main
struct CairoWeatherWidget: Widget {
    let kind = "CairoWeatherWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CairoWeatherProvider()) { entry in
            CairoWeatherWidgetView(entry: entry)
        }
        .configurationDisplayName("طقس القاهرة")
        .description("درجة الحرارة وحالة الطقس في القاهرة بتصميم ملون.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
