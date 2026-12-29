import KettuKit
import SwiftUI

/// Perception's `WithPerceptionTracking` for views alone. The library's own has an initializer for
/// each kind of content (toolbars, charts, scenes and more), and the compiler tries them all at
/// every use: nested as they are here, one page can take it minutes. Content that is not a view
/// uses the library's own, as `PerceptionTracking`.
struct WithPerceptionTracking<Content: View>: View {
  private let content: () -> Content

  init(@ViewBuilder content: @escaping () -> Content) { self.content = content }

  @_disfavoredOverload
  init(content: @escaping @autoclosure () -> Content) { self.content = content }

  var body: PerceptionTracking<Content> { PerceptionTracking(content: content) }
}
