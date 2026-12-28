import SwiftUI

struct ForecastCard: View {
  struct Report: Decodable {
    struct Now: Decodable { let temperature_2m: Double, precipitation: Double, time: String }
    struct Days: Decodable {
      let time: [String], temperature_2m_max: [Double], precipitation_probability_max: [Int]
    }
    let current: Now, daily: Days
  }
  let expanded: Bool
  private let cities = [
    "Moscow", "Saint Petersburg", "London", "Berlin", "New York", "Tokyo", "Dubai", "Almaty",
    "Tbilisi",
  ]
  private let points = [
    "55.75,37.62", "59.94,30.31", "51.51,-0.13", "52.52,13.41", "40.71,-74.01", "35.68,139.69",
    "25.20,55.27", "43.24,76.89", "41.72,44.79",
  ]
  @AppStorage("weatherCity") var city = 0
  @AppStorage("weatherReport") var data = Data()
  @State private var loading = false
  @State private var failed = false
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if expanded {
        HStack {
          Picker("City", selection: $city) {
            ForEach(cities.indices, id: \.self) { i in Text(LocalizedStringKey(cities[i])).tag(i) }
          }.disabled(loading).onChange(of: city) {
            data = Data()
            failed = false
          }
          Button("Request forecast") { loading = true }.disabled(loading)
        }
        Text("Open-Meteo receives city coordinates and your IP address.").font(.caption)
          .foregroundStyle(.secondary)
      }
      if failed { Text("Forecast unavailable") }
      if let report = try? JSONDecoder().decode(Report.self, from: data),
        cities.indices.contains(city)
      {
        HStack {
          Text("\(Int(report.current.temperature_2m.rounded()))°").font(.title2)
          Text(LocalizedStringKey(cities[city])).lineLimit(1)
          Text("\(report.current.precipitation.formatted()) mm").foregroundStyle(.secondary)
        }
        HStack {
          Text(report.current.time.replacingOccurrences(of: "T", with: " ")).lineLimit(1)
          Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
        }.font(.caption)
        if expanded {
          HStack {
            ForEach(report.daily.time.indices, id: \.self) { i in
              if report.daily.temperature_2m_max.indices.contains(i),
                report.daily.precipitation_probability_max.indices.contains(i)
              {
                VStack {
                  Text(String(report.daily.time[i].suffix(5)))
                  Text("\(Int(report.daily.temperature_2m_max[i].rounded()))°")
                  Label("\(report.daily.precipitation_probability_max[i])%", systemImage: "drop")
                    .font(.caption)
                }.frame(maxWidth: .infinity)
              }
            }
          }
        }
      } else if !expanded {
        Text("Choose a city").foregroundStyle(.secondary)
      }
    }.task(id: loading) {
      guard loading, points.indices.contains(city) else { return }
      defer { loading = false }
      let pair = points[city].split(separator: ",")
      let endpoint =
        "https://api.open-meteo.com/v1/forecast?latitude=\(pair[0])&longitude=\(pair[1])&current=temperature_2m,precipitation&daily=temperature_2m_max,precipitation_probability_max&timezone=auto&forecast_days=5"
      do {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let (bytes, _) = try await session.data(from: URL(string: endpoint)!)
        _ = try JSONDecoder().decode(Report.self, from: bytes)
        try Task.checkCancellation()
        data = bytes
        failed = false
      } catch { failed = !Task.isCancelled }
    }
  }
}
