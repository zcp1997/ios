import SwiftUI

// MARK: A button that repeats while it is held

struct ButtonRepeatBehavior {
  fileprivate let repeats: Bool
  static let enabled = ButtonRepeatBehavior(repeats: true)
  static let disabled = ButtonRepeatBehavior(repeats: false)
}

extension View {
  /// A `Button` cannot repeat on iOS 16, so one that does is a `RepeatButton`; this keeps the name.
  func buttonRepeatBehavior(_ behavior: ButtonRepeatBehavior) -> some View {
    environment(\.buttonRepeats, behavior.repeats)
  }
}

private struct ButtonRepeatsKey: EnvironmentKey {
  static let defaultValue = false
}

extension EnvironmentValues {
  var buttonRepeats: Bool {
    get { self[ButtonRepeatsKey.self] }
    set { self[ButtonRepeatsKey.self] = newValue }
  }
}

/// A button that acts once when tapped, and again and again while it is held and
/// `buttonRepeatBehavior` allows it.
struct RepeatButton<Label: View>: View {
  let action: () -> Void
  @ViewBuilder let label: () -> Label
  @Environment(\.buttonRepeats) private var repeats
  @State private var loop: Task<Void, Never>?
  @State private var repeated = false
  /// Goes back by itself when the finger lifts and when something takes the touch away.
  @GestureState private var held = false

  var body: some View {
    Button {
      // The tap that ends a hold is not one more.
      if repeated { repeated = false } else { action() }
    } label: {
      label()
    }
    .simultaneousGesture(
      LongPressGesture(minimumDuration: 0.4).sequenced(before: DragGesture(minimumDistance: 0))
        .updating($held) { value, held, _ in
          if case .second(true, _) = value { held = true }
        }
    )
    .onChange(of: held) { _, now in
      if now, repeats { start() } else { stop() }
    }
    .onDisappear { stop() }
  }

  private func start() {
    loop?.cancel()
    repeated = true
    loop = Task {
      while !Task.isCancelled {
        action()
        try? await Task.sleep(for: .milliseconds(90))
      }
    }
  }

  private func stop() {
    guard loop != nil else { return }
    loop?.cancel()
    loop = nil
    // The button's own tap comes with the finger that lifts, or not at all.
    Task { repeated = false }
  }
}
