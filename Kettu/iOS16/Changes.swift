import KettuKit
import SwiftUI
import UIKit

// What SwiftUI gained in iOS 17 around a value that changes, under the same names, so the views that
// use it stay as they are upstream. A declaration of the app's own wins over SwiftUI's.

extension View {
  func onChange<V: Equatable>(
    of value: V, initial: Bool = false, _ action: @escaping (_ old: V, _ new: V) -> Void
  ) -> some View {
    modifier(ChangeWatch(value: value, initial: initial, action: action))
  }

  func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping () -> Void) -> some View {
    modifier(ChangeWatch(value: value, initial: initial, action: { _, _ in action() }))
  }
}

/// iOS 16 calls the action of the view as it was before the change, with what that one had captured.
/// iOS 17 calls the one drawn with the new value, and so does this.
private struct ChangeWatch<V: Equatable>: ViewModifier {
  let value: V
  let initial: Bool
  let action: (V, V) -> Void
  @State private var box = Box()

  final class Box {
    var last: V?
    var action: ((V, V) -> Void)?
    var began = false
    nonisolated init() {}
    // Swift 6.3 crashes on the deinit it makes for this class (see ObservedByKey).
    nonisolated deinit {}
  }

  func body(content: Content) -> some View {
    box.action = action
    if box.last == nil { box.last = .some(value) }
    return content
      .onChange(of: value, perform: { [box] next in
        let old = box.last ?? next
        box.last = .some(next)
        box.began = true
        box.action?(old, next)
      })
      .onAppear { [box] in
        guard initial, !box.began else { return }
        box.began = true
        box.action?(value, value)
      }
  }
}

// MARK: Feedback

struct SensoryFeedback: Equatable {
  enum Weight { case light, medium, heavy }

  private enum Kind: Equatable {
    case success, warning, error, selection
    case impact(Weight, Double)
  }

  private let kind: Kind

  static let success = SensoryFeedback(kind: .success)
  static let warning = SensoryFeedback(kind: .warning)
  static let error = SensoryFeedback(kind: .error)
  static let selection = SensoryFeedback(kind: .selection)
  static let impact = SensoryFeedback.impact(weight: .medium)
  static func impact(weight: Weight, intensity: Double = 1) -> SensoryFeedback {
    SensoryFeedback(kind: .impact(weight, intensity))
  }

  @MainActor func play() {
    switch kind {
    case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
    case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
    case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
    case .selection: UISelectionFeedbackGenerator().selectionChanged()
    case .impact(let weight, let intensity):
      let style: UIImpactFeedbackGenerator.FeedbackStyle =
        switch weight {
        case .light: .light
        case .medium: .medium
        case .heavy: .heavy
        }
      UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
    }
  }
}

extension View {
  func sensoryFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T) -> some View {
    modifier(ChangeWatch(value: trigger, initial: false) { _, _ in feedback.play() })
  }

  func sensoryFeedback<T: Equatable>(
    _ feedback: SensoryFeedback, trigger: T, condition: @escaping (_ old: T, _ new: T) -> Bool
  ) -> some View {
    modifier(ChangeWatch(value: trigger, initial: false) { if condition($0, $1) { feedback.play() } })
  }

  func sensoryFeedback<T: Equatable>(
    trigger: T, _ feedback: @escaping (_ old: T, _ new: T) -> SensoryFeedback?
  ) -> some View {
    modifier(ChangeWatch(value: trigger, initial: false) { feedback($0, $1)?.play() })
  }
}

// MARK: Pages

extension View {
  /// Pushes the page of `item` while there is one. The page of the last item stays on the way out.
  func navigationDestination<D: Hashable, C: View>(
    item: Binding<D?>, @ViewBuilder destination: @escaping (D) -> C
  ) -> some View {
    modifier(ItemDestination(item: item, destination: destination))
  }
}

private struct ItemDestination<D: Hashable, C: View>: ViewModifier {
  @Binding var item: D?
  let destination: (D) -> C
  @State private var kept = Kept()

  final class Kept {
    var item: D?
    nonisolated init() {}
    // Swift 6.3 crashes on the deinit it makes for this class (see ObservedByKey).
    nonisolated deinit {}
  }

  func body(content: Content) -> some View {
    if let item { kept.item = item }
    let shown = Binding(get: { item != nil }, set: { if !$0 { item = nil } })
    return content.navigationDestination(isPresented: shown) {
      WithPerceptionTracking {
        if let page = item ?? kept.item { destination(page).id(page) }
      }
    }
  }
}
