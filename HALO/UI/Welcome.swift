import SwiftUI

struct Welcome: View {
  let model: Model
  let host: MainWindow
  @Environment(\.accessibilityReduceMotion) var systemReduce
  @AppStorage("reduce") var reduce = false
  @AppStorage("eco") var eco = false
  @AppStorage("language") var language = ""
  @State private var entered = false
  @State private var demo = false
  @GestureState private var drag: (widget: Widget, offset: CGFloat)?
  var motion: Animation {
    systemReduce || reduce || eco
      ? .easeOut(duration: 0.14) : .spring(response: 0.46, dampingFraction: 0.86)
  }
  var index: Int { host.page == .welcome ? 0 : host.page == .choose ? 1 : 2 }
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        Picker("Language", selection: $language) {
          Text("Automatic").tag("")
          Text("English").tag("en")
          Text("Русский").tag("ru")
        }.labelsHidden().fixedSize().controlSize(.small)
      }.padding(.horizontal, 24).frame(height: 52)
      VStack(spacing: 12) {
        switch host.page {
        case .welcome:
          Brand().frame(width: 132, height: 132)
            .scaleEffect(entered || reduce || systemReduce || eco ? 1 : 0.82)
            .opacity(entered ? 1 : 0)
            .padding(.bottom, 8)
          Text("Welcome to HALO").font(.system(size: 32, weight: .semibold))
          Text("Your music, timers and tools appear when you point to the top of your screen.")
            .font(.title3).foregroundStyle(.secondary).frame(width: 456).fixedSize(
              horizontal: false, vertical: true)
        case .choose:
          Text("Choose widgets").font(.system(size: 28, weight: .semibold))
          Text("Select the cards you want to see on hover.").foregroundStyle(.secondary)
          ScrollView { CardPicker(model: model) }.frame(width: 536, height: 220)
        case .tryIt:
          demoArea
          Text("Try it now").font(.system(size: 28, weight: .semibold))
          Text(
            model.widgets.cards.isEmpty
              ? "Choose widgets to try rearranging them."
              : model.widgets.cards.count > 1
                ? "Drag one card onto another to swap widgets. Right-click a card to edit the panel."
                : "Right-click a card to add more widgets."
          )
          .font(.title3).foregroundStyle(.secondary).frame(width: 488).fixedSize(
            horizontal: false, vertical: true)
          Button("Open dashboard") { model.open() }.controlSize(.large)
        case .preferences: EmptyView()
        }
      }.multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity)
      HStack(spacing: 8) {
        ForEach(0..<3) { i in
          Capsule().fill(i == index ? Color.primary : Color.secondary.opacity(0.25))
            .frame(width: i == index ? 16 : 6, height: 6)
        }
      }.accessibilityHidden(true).padding(.bottom, 16)
      HStack {
        Button(index == 0 ? "Skip" : "Back") {
          if index == 0 { host.finish() } else { host.page = index == 1 ? .welcome : .choose }
        }.buttonStyle(.plain).foregroundStyle(.secondary)
        Spacer()
        Button {
          if index == 2 {
            model.close()
            host.finish()
          } else {
            host.page = index == 0 ? .choose : .tryIt
          }
        } label: {
          Text(index == 2 ? "Done" : "Continue").frame(minWidth: 104)
        }
        .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
        .disabled(index == 1 && model.widgets.cards.isEmpty)
      }.padding(.horizontal, 36).frame(height: 56).padding(.bottom, 20)
    }.background(Color(nsColor: .windowBackgroundColor))
      .animation(motion, value: host.page)
      .onAppear { withAnimation(motion) { entered = true } }
  }
  private var demoArea: some View {
    let cards = Array(model.widgets.cards.prefix(2))
    let bridge = model.style == .bridge
    let shape = Silhouette(
      radius: demo ? 24 : 12, neck: bridge ? 112 : 0, bar: bridge ? 20 : 0, spread: demo ? 1 : 0,
      shoulderRadius: 24
    ).motionEnabled(!(reduce || systemReduce || eco))
    return VStack(spacing: 0) {
      shape.fill(.black)
        .frame(
          width: demo ? (cards.count == 2 ? 456 : 256) : 128,
          height: demo ? (bridge ? 110 : 108) : 32
        )
        .overlay(alignment: .top) {
          if demo {
            HStack(spacing: 8) {
              if cards.isEmpty {
                Button("Choose widgets") { host.page = .choose }.frame(height: 56)
              }
              ForEach(cards) { widget in
                let moving = drag?.widget == widget
                HStack(spacing: 8) {
                  WidgetTitle(widget: widget)
                  Image(systemName: "line.3.horizontal").foregroundStyle(PanelInk.secondary)
                }.padding(.horizontal, 12).frame(width: 204, height: 56)
                  .background(
                    Color(white: moving ? 0.21 : 0.11),
                    in: .rect(cornerRadius: 12, style: .circular)
                  )
                  .contentShape(Rectangle())
                  .contextMenu { CardMenu(model: model, widget: widget) }
                  .gesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .named("demo"))
                      .updating($drag) { value, state, _ in
                        if cards.count == 2 { state = (widget, value.translation.width) }
                      }.onEnded { value in
                        guard cards.count == 2, value.location.y >= 0, value.location.y <= 56,
                          value.location.x >= 0, value.location.x < 416
                        else { return }
                        let target = cards[value.location.x < 208 ? 0 : 1]
                        model.widgets.swapCards(widget, target)
                      }
                  )
                  .offset(x: moving ? drag?.offset ?? 0 : 0).zIndex(moving ? 1 : 0)
              }
            }.coordinateSpace(name: "demo").environment(\.colorScheme, .dark)
              .animation(motion, value: cards).padding(.top, bridge ? 42 : 36)
              .transition(.opacity)
          }
        }.clipShape(shape).animation(motion, value: demo)
        .onHover { if $0 { demo = true } }
      Spacer(minLength: 0)
    }.frame(width: 520, height: 132, alignment: .top)
      .background(.quaternary, in: .rect(cornerRadius: 20))
      .task {
        do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
        demo = true
      }
  }
}

struct CardPicker: View {
  let model: Model
  var body: some View {
    VStack(spacing: 8) {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 5)
      {
        ForEach(model.widgets.order) { widget in
          let selected = model.widgets.cards.contains(widget)
          Button {
            model.widgets.pin(widget, !selected)
          } label: {
            HStack(spacing: 4) {
              Image(systemName: widget.icon).foregroundStyle(Color.secondary).frame(width: 17)
              Text(LocalizedStringKey(widget.id)).font(.callout.weight(.medium)).lineLimit(1)
                .minimumScaleFactor(0.82)
              Spacer(minLength: 0)
              Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected ? Color.accentColor : Color.secondary.opacity(0.45))
            }.padding(.horizontal, 8).frame(height: 32)
              .background(
                selected ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.07),
                in: .rect(cornerRadius: 10)
              )
              .contentShape(.rect(cornerRadius: 10))
          }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
        }
      }
      Text("Calendar requests access. Clipboard automatically saves new copies.").font(.caption)
        .foregroundStyle(.secondary)
    }
  }
}
