import SwiftUI
import UIKit

// iOS 17's springs and what else it gave animations, under the same names.

extension Animation {
  static func spring(duration: TimeInterval = 0.5, bounce: Double = 0, blendDuration: Double = 0) -> Animation {
    .spring(
      response: duration, dampingFraction: bounce < 0 ? 1 / (1 + max(bounce, -0.99)) : 1 - bounce,
      blendDuration: blendDuration)
  }

  static var smooth: Animation { spring(duration: 0.5) }
  static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation {
    spring(duration: duration, bounce: extraBounce)
  }

  static var snappy: Animation { spring(duration: 0.5, bounce: 0.15) }
  static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation {
    spring(duration: duration, bounce: 0.15 + extraBounce)
  }

  static var bouncy: Animation { spring(duration: 0.5, bounce: 0.3) }
  static func bouncy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation {
    spring(duration: duration, bounce: 0.3 + extraBounce)
  }
}

/// `withAnimation` that says when it is over, which iOS 16 does not: there `lasting` seconds tell.
func animate(
  _ animation: Animation, lasting: TimeInterval, _ body: () -> Void, completion: @escaping () -> Void
) {
  if #available(iOS 17.0, *) {
    SwiftUI.withAnimation(animation, completionCriteria: .logicallyComplete, body, completion: completion)
  } else {
    SwiftUI.withAnimation(animation, body)
    DispatchQueue.main.asyncAfter(deadline: .now() + lasting, execute: completion)
  }
}

extension View {
  /// Changes the transaction of the updates that come with a new `value`.
  func transaction<V: Equatable>(value: V, _ transform: @escaping (inout Transaction) -> Void) -> some View {
    modifier(ChangedTransaction(value: value, transform: transform))
  }

  func onGeometryChange<T: Equatable & Sendable>(
    for type: T.Type, of transform: @escaping @Sendable (GeometryProxy) -> T,
    action: @escaping (_ old: T, _ new: T) -> Void
  ) -> some View {
    modifier(GeometryPair(transform: transform, action: action))
  }
}

private struct ChangedTransaction<V: Equatable>: ViewModifier {
  let value: V
  let transform: (inout Transaction) -> Void
  @State private var box = Box()

  final class Box {
    var last: V?
    var changed = false
    nonisolated init() {}
    // Swift 6.3 crashes on the deinit it makes for this class (see ObservedByKey).
    nonisolated deinit {}
  }

  func body(content: Content) -> some View {
    if let last = box.last, last != value {
      box.changed = true
      // The update the value came with is over by the next turn.
      DispatchQueue.main.async { [box] in box.changed = false }
    }
    box.last = .some(value)
    return content.transaction { [box] in if box.changed { transform(&$0) } }
  }
}

private struct GeometryPair<T: Equatable & Sendable>: ViewModifier {
  let transform: @Sendable (GeometryProxy) -> T
  let action: (T, T) -> Void
  @State private var box = Box()

  final class Box {
    var last: T?
    nonisolated init() {}
    // Swift 6.3 crashes on the deinit it makes for this class (see ObservedByKey).
    nonisolated deinit {}
  }

  func body(content: Content) -> some View {
    content.onGeometryChange(for: T.self, of: transform) { next in
      let old = box.last ?? next
      box.last = .some(next)
      action(old, next)
    }
  }
}

/// Words for VoiceOver to say.
enum AccessibilityNotification {
  struct Announcement {
    private let words: String

    init(_ words: String) { self.words = words }
    init(_ words: LocalizedStringResource) { self.words = String(localized: words) }

    func post() { UIAccessibility.post(notification: .announcement, argument: words) }
  }
}
