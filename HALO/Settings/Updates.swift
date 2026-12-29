import Sparkle
import SwiftUI

@MainActor final class ReleaseUpdates: NSObject, SPUUpdaterDelegate {
  static let shared = ReleaseUpdates()
  private var controller: SPUStandardUpdaterController?
  private var feed: String?
  static func valid(_ slug: String) -> Bool {
    let parts = slug.split(separator: "/", omittingEmptySubsequences: false)
    return parts.count == 2
      && parts.allSatisfy { part in
        !part.isEmpty && part != "." && part != ".." && part.count <= 100
          && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) }
      }
  }
  func start(manual: Bool) {
    let d = UserDefaults.standard
    guard manual || d.bool(forKey: "autoRelease"),
      Self.valid(d.string(forKey: "releaseRepo") ?? "cldwarr/HALO")
    else { return }
    let repo = d.string(forKey: "releaseRepo") ?? "cldwarr/HALO"
    let beta = d.bool(forKey: "betaChannel")
    feed =
      "https://github.com/" + repo + "/releases/"
      + (beta ? "download/halo-beta/" : "latest/download/") + "appcast.xml"
    if controller == nil {
      controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    }
    guard let controller else { return }
    controller.updater.automaticallyChecksForUpdates = d.bool(forKey: "autoRelease")
    if manual { controller.checkForUpdates(nil) }
  }
  func disable() { controller?.updater.automaticallyChecksForUpdates = false }
  func feedURLString(for updater: SPUUpdater) -> String? { feed }
}
struct UpdatePane: View {
  @AppStorage("releaseRepo") var slug = "cldwarr/HALO"
  @AppStorage("betaChannel") var beta = false
  @AppStorage("autoRelease") var automatic = false
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("GitHub Releases").font(.headline)
      TextField("Owner/repository", text: $slug).onChange(of: slug) {
        automatic = false
        ReleaseUpdates.shared.disable()
      }
      Picker("Channel", selection: $beta) {
        Text("Stable").tag(false)
        Text("Beta").tag(true)
      }.pickerStyle(.segmented).onChange(of: beta) { ReleaseUpdates.shared.start(manual: false) }
      Toggle("Check automatically", isOn: $automatic).disabled(!ReleaseUpdates.valid(slug))
        .onChange(of: automatic) {
          if automatic {
            ReleaseUpdates.shared.start(manual: false)
          } else {
            ReleaseUpdates.shared.disable()
          }
        }
      Button("Check for updates") { ReleaseUpdates.shared.start(manual: true) }.disabled(
        !ReleaseUpdates.valid(slug))
      Text("Requires a GitHub release with a signed HALO update.").foregroundStyle(.secondary).font(
        .caption)
    }
  }
}
