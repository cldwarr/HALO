import SwiftUI
import UniformTypeIdentifiers

actor PublicReader {
  struct Result: Sendable, Identifiable {
    let id = UUID()
    let text: String
    var url: URL? = nil
  }
  private func request<T: Decodable>(_ path: String, _ type: T.Type) async throws -> T {
    guard let url = URL(string: path) else { throw URLError(.badURL) }
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    let (data, response) = try await session.data(from: url)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
      throw URLError(.badServerResponse)
    }
    return try JSONDecoder().decode(type, from: data)
  }
  func github(_ slug: String) async throws -> [Result] {
    struct Pull: Decodable { let title: String, number: Int }
    struct Run: Decodable { let name: String, status: String, conclusion: String?, id: Int }
    struct Runs: Decodable { let workflow_runs: [Run] }
    let api = "https://api.github.com/repos/" + slug
    let base = "https://github.com/" + slug
    let pulls = try await request(api + "/pulls?per_page=6", [Pull].self)
    let runs = try? await request(api + "/actions/runs?per_page=3", Runs.self)
    var rows = pulls.map {
      Result(text: "#\($0.number)  " + $0.title, url: URL(string: base + "/pull/\($0.number)"))
    }
    if rows.isEmpty { rows = [Result(text: localized("No open pull requests"))] }
    rows +=
      runs?.workflow_runs.map {
        Result(
          text: $0.name + " · " + ($0.conclusion ?? $0.status),
          url: URL(string: base + "/actions/runs/\($0.id)"))
      } ?? []
    return rows
  }
  func exchange(_ base: String, _ quote: String) async throws -> [Result] {
    struct Rate: Decodable { let date: String, rate: Double }
    let value = try await request(
      "https://api.frankfurter.dev/v2/rate/" + base + "/" + quote, Rate.self)
    return [
      Result(text: "1 " + base + " = " + value.rate.formatted() + " " + quote),
      Result(text: value.date + " · Frankfurter"),
    ]
  }
}
struct RemoteCard: View {
  let widget: Widget
  let expanded: Bool
  @AppStorage("publicRepo") var slug = "cldwarr/HALO"
  @AppStorage("rateFrom") var from = "USD"
  @AppStorage("rateTo") var to = "EUR"
  @State private var rows: [PublicReader.Result] = []
  @State private var request = 0
  @State private var loading = false
  let codes = ["USD", "EUR", "GBP", "JPY", "CNY", "RUB", "KZT", "CHF", "CAD", "TRY", "AED"]
  func currency(_ value: Binding<String>) -> some View {
    Picker("", selection: value) { ForEach(codes, id: \.self) { c in Text(c).tag(c) } }
      .labelsHidden()
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        if widget == .github {
          if expanded {
            TextField("Public owner/repository", text: $slug).onTapGesture {}
          } else {
            Text(slug.isEmpty ? localized("Choose a repository") : slug).lineLimit(1)
          }
        } else if expanded {
          currency($from)
          currency($to)
        } else {
          Text(from + " → " + to)
        }
        if expanded || widget == .currency || !slug.isEmpty {
          Button("Refresh") { request += 1 }.disabled(
            loading || (widget == .github ? !ReleaseUpdates.valid(slug) : from == to))
        }
      }.disabled(loading)
      if loading {
        ProgressView().controlSize(.small)
      } else if !rows.isEmpty {
        ScrollView {
          VStack(alignment: .leading, spacing: 5) {
            ForEach(rows) { item in
              if let url = item.url {
                Link(item.text, destination: url).lineLimit(1)
              } else {
                Text(item.text).lineLimit(1)
              }
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      if expanded && widget == .github {
        Link("GitHub notifications", destination: URL(string: "https://github.com/notifications")!)
      }
    }.onChange(of: slug + from + to) { rows = [] }.task(id: request) {
      guard request > 0 else { return }
      loading = true
      defer { loading = false }
      do {
        let service = PublicReader()
        if widget == .github {
          rows = try await service.github(slug)
        } else {
          rows = try await service.exchange(from, to)
        }
      } catch { rows = [.init(text: localized("No data available"))] }
    }
  }
}

@Observable @MainActor final class FileTransfer {
  var progress: Double?
  var active = false
  var file: URL?
  var failed = false
  var changed: (() -> Void)?
  private var task: URLSessionDownloadTask?
  private var observation: NSKeyValueObservation?
  private var session: URLSession?
  private var generation = UUID()
  func cancel() {
    generation = UUID()
    observation = nil
    task?.cancel()
    task = nil
    session?.invalidateAndCancel()
    session = nil
    active = false
    progress = nil
    changed?()
  }
  func download(_ url: URL) {
    guard url.scheme == "https", url.host != nil else { return }
    cancel()
    let id = generation
    file = nil
    failed = false
    active = true
    changed?()
    let client = URLSession(configuration: .ephemeral)
    session = client
    let next = client.downloadTask(with: url) { [weak self] temp, response, error in
      var saved: URL?
      if let temp, let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
        error == nil
      {
        let folder = URL.downloadsDirectory.appending(path: "HALO").appending(
          path: UUID().uuidString)
        let name = (http.suggestedFilename ?? url.lastPathComponent).filter {
          $0.isLetter || $0.isNumber || "-_.".contains($0)
        }
        let target = folder.appendingPathComponent("Download-" + String(name.prefix(100)))
        do {
          try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
          try FileManager.default.moveItem(at: temp, to: target)
          saved = target
        } catch {}
      }
      let result = saved
      Task { @MainActor in
        guard let self, self.generation == id else { return }
        self.file = result
        self.failed = result == nil
        self.cancel()
      }
    }
    task = next
    observation = next.progress.observe(\.fractionCompleted, options: [.new]) {
      [weak self] value, _ in
      guard value.totalUnitCount > 0 else { return }
      let fraction = floor(value.fractionCompleted * 100) / 100
      Task { @MainActor in
        guard let self, self.generation == id, self.progress != fraction else { return }
        self.progress = fraction
      }
    }
    next.resume()
  }
}
struct TransferCard: View {
  let model: Model
  let expanded: Bool
  @State private var link = ""
  var body: some View {
    let transfer = model.transfer
    VStack(alignment: .leading) {
      if transfer.active {
        if let fraction = transfer.progress {
          ProgressView(value: fraction)
          Text(fraction, format: .percent)
        } else {
          ProgressView()
        }
        Button("Cancel") { transfer.cancel() }
      } else if let url = transfer.file {
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        Button("New download") {
          transfer.file = nil
          link = ""
        }
      } else if expanded {
        TextField("https://", text: $link).onTapGesture {}
        Button("Download to Mac") { if let url = URL(string: link) { transfer.download(url) } }
          .disabled(URL(string: link)?.scheme != "https" || URL(string: link)?.host == nil)
        if transfer.failed { Text("Download failed").foregroundStyle(.orange) }
      } else {
        Text("Download from URL").foregroundStyle(.secondary)
      }
    }
  }
}
