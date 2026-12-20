import WidgetKit
import SwiftUI

// Cairo weather widget — add this file to a Widget Extension target in Xcode.
// Uses Open-Meteo (no API key required). Set the extension deployment target to iOS 17+.

struct CairoWeatherEntry: TimelineEntry {
    let date: Date
    let temperature: Int
    let high: Int
    let low: Int
    let code: Int
    let isLoading: Bool

    static let placeholder = CairoWeatherEntry(date: .now, temperature: 27, high: 30, low: 20, code: 1, isLoading: false)
}

struct CairoWeatherProvider: TimelineProvider {
    func placeholder(in context: Context) -> CairoWeatherEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (CairoWeatherEntry) -> Void) {
        if context.isPreview { completion(.placeholder); return }
        Task { completion(await fetchEntry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CairoWeatherEntry>) -> Void) {
        Task {
            let entry = await fetchEntry()
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(30 * 60))))
        }
    }

    private func fetchEntry() async -> CairoWeatherEntry {
        // Cairo coordinates; Open-Meteo returns Celsius and WMO weather codes.
        let urlString = "https://api.open-meteo.com/v1/forecast?latitude=30.0444&longitude=31.2357&current=temperature_2m,weather_code&daily=temperature_2m_max,temperature_2m_min&forecast_days=1&timezone=Africa%2FCairo"
        guard let url = URL(string: urlString),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let response = try? JSONDecoder().decode(OpenMeteoResponse.self, from: data),
              let current = response.current,
              let high = response.daily?.temperatureMax.first,
              let low = response.daily?.temperatureMin.first else {
            return CairoWeatherEntry(date: .now, temperature: 0, high: 0, low: 0, code: -1, isLoading: true)
        }
        return CairoWeatherEntry(date: .now, temperature: Int(current.temperature.rounded()), high: Int(high.rounded()), low: Int(low.rounded()), code: current.weatherCode, isLoading: false)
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
    enum CodingKeys: String, CodingKey {
        case current
        case daily
    }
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
        case 51...67: return ("cloud.drizzle.fill", "رذاذ ومطر", "🌦️")
        case 71...77: return ("cloud.snow.fill", "ثلج", "❄️")
        case 80...82: return ("cloud.heavyrain.fill", "زخات مطر", "🌧️")
        case 95...99: return ("cloud.bolt.rain.fill", "عواصف رعدية", "⛈️")
        default: return ("sun.max.fill", "طقس القاهرة", "🌞")
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.30, green: 0.17, blue: 0.72), Color(red: 0.10, green: 0.55, blue: 0.78), Color(red: 0.16, green: 0.76, blue: 0.72)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.10)).frame(width: 150).offset(x: 105, y: -65)
            Circle().fill(.white.opacity(0.08)).frame(width: 100).offset(x: -115, y: 75)
            content.padding(16)
        }
        .containerBackground(.clear, for: .widget)
        .environment(\.layoutDirection, .rightToLeft)
    }

    @ViewBuilder private var content: some View {
        if entry.isLoading {
            VStack(alignment: .leading, spacing: 8) {
                Text("القاهرة").font(.headline.bold())
                Text("الطقس مش متاح دلوقتي").font(.caption)
                Text("جرّب بعد شوية ↻").font(.caption2).opacity(0.8)
            }.foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if family == .systemSmall {
            VStack(alignment: .leading, spacing: 2) {
                HStack { Text("القاهرة").font(.headline.bold()); Spacer(); Text(weather.emoji).font(.title2) }
                Text("\(entry.temperature)°").font(.system(size: 42, weight: .semibold, design: .rounded)).minimumScaleFactor(0.7).lineLimit(1)
                Text(weather.title).font(.caption)
                Spacer(minLength: 4)
                Text("العظمى \(entry.high)°  ·  الصغرى \(entry.low)°").font(.caption2).lineLimit(1).minimumScaleFactor(0.75)
            }.foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("القاهرة").font(.headline.bold())
                    Text(weather.title).font(.subheadline)
                    Text("العظمى \(entry.high)°  ·  الصغرى \(entry.low)°").font(.caption)
                }
                Spacer(minLength: 0)
                VStack(spacing: 0) {
                    Image(systemName: weather.symbol).symbolRenderingMode(.palette).foregroundStyle(.yellow, .white).font(.system(size: 32))
                    Text("\(entry.temperature)°").font(.system(size: 40, weight: .semibold, design: .rounded)).minimumScaleFactor(0.7).lineLimit(1)
                }
            }.foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .configurationDisplayName("طقس القاهرة روش")
        .description("درجة الحرارة وحالة الطقس في القاهرة بتصميم ملون.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
