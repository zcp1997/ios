import AppIntents
import SwiftUI

/// iOS 17's name for an intent that a Live Activity runs in the app. Nothing here draws one.
nonisolated protocol LiveActivityIntent: AppIntent {}

extension Button {
  /// A button that runs an intent. Before iOS 17 only the app itself can: in a Siri snippet, which
  /// iOS 16 shows as a picture, it does nothing.
  init(intent: some AppIntent, @ViewBuilder label: () -> Label) {
    self.init {
      Task { _ = try? await intent.perform() }
    } label: {
      label()
    }
  }
}
