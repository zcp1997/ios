import SwiftUI
import UIKit

/// iOS 18's `UIGestureRecognizerRepresentable` under the same name: a recognizer of UIKit's on a
/// SwiftUI view. Here the recognizer sits on the view around it and takes only the touches that
/// begin inside, so the view below keeps its own.
protocol UIGestureRecognizerRepresentable {
  associatedtype Recognizer: UIGestureRecognizer
  associatedtype Coordinator = Void
  typealias Context = RecognizerContext<Coordinator>
  typealias CoordinateSpaceConverter = RecognizerConverter

  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator
  func makeUIGestureRecognizer(context: Context) -> Recognizer
  func updateUIGestureRecognizer(_ recognizer: Recognizer, context: Context)
  func handleUIGestureRecognizerAction(_ recognizer: Recognizer, context: Context)
}

extension UIGestureRecognizerRepresentable {
  func updateUIGestureRecognizer(_ recognizer: Recognizer, context: Context) {}
  func handleUIGestureRecognizerAction(_ recognizer: Recognizer, context: Context) {}
}

extension UIGestureRecognizerRepresentable where Coordinator == Void {
  func makeCoordinator(converter: CoordinateSpaceConverter) {}
}

struct RecognizerContext<Coordinator> {
  let coordinator: Coordinator
  let converter: RecognizerConverter
}

final class RecognizerConverter {
  fileprivate weak var view: UIView?
  fileprivate weak var recognizer: UIGestureRecognizer?
  /// Where the finger is in the view the gesture is on.
  var localLocation: CGPoint { view.flatMap { recognizer?.location(in: $0) } ?? .zero }
}

extension View {
  func gesture<R: UIGestureRecognizerRepresentable>(_ gesture: R) -> some View {
    background(RecognizerSpot(gesture: gesture))
  }
}

private struct RecognizerSpot<R: UIGestureRecognizerRepresentable>: UIViewRepresentable {
  let gesture: R

  func makeCoordinator() -> Holder { Holder(gesture) }

  func makeUIView(context: Context) -> SpotView {
    let view = SpotView()
    context.coordinator.stand(on: view)
    return view
  }

  func updateUIView(_ view: SpotView, context: Context) { context.coordinator.update(gesture) }

  static func dismantleUIView(_ view: SpotView, coordinator: Holder) { view.leave() }

  final class Holder: NSObject {
    private var gesture: R
    private let context: RecognizerContext<R.Coordinator>
    private let gate = TouchGate()
    private var recognizer: R.Recognizer?

    init(_ gesture: R) {
      self.gesture = gesture
      let converter = RecognizerConverter()
      context = RecognizerContext(coordinator: gesture.makeCoordinator(converter: converter), converter: converter)
    }

    // Swift 6.3 crashes on the deinit it makes for this class (see ObservedByKey).
    nonisolated deinit {}

    func stand(on view: SpotView) {
      let recognizer = gesture.makeUIGestureRecognizer(context: context)
      gate.view = view
      gate.inner = recognizer.delegate
      recognizer.delegate = gate
      recognizer.addTarget(self, action: #selector(acted))
      context.converter.view = view
      context.converter.recognizer = recognizer
      self.recognizer = recognizer
      view.recognizer = recognizer
    }

    func update(_ next: R) {
      gesture = next
      if let recognizer { gesture.updateUIGestureRecognizer(recognizer, context: context) }
    }

    @objc private func acted() {
      if let recognizer { gesture.handleUIGestureRecognizerAction(recognizer, context: context) }
    }
  }
}

/// Lets a recognizer take only the touches over its view, and asks the gesture's own delegate the rest.
private final class TouchGate: NSObject, UIGestureRecognizerDelegate {
  weak var view: UIView?
  weak var inner: (any UIGestureRecognizerDelegate)?

  func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
    guard let view, view.window != nil else { return false }
    return view.bounds.contains(touch.location(in: view))
  }

  func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
    inner?.gestureRecognizerShouldBegin?(recognizer) ?? true
  }

  /// A pinch goes on while the page scrolls with it, as in any zooming scroll view.
  func gestureRecognizer(
    _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
  ) -> Bool {
    recognizer is UIPinchGestureRecognizer && other is UIPanGestureRecognizer
  }
}

/// Marks where the gesture's view is, and puts the recognizer on what takes the touches there.
private final class SpotView: UIView {
  var recognizer: UIGestureRecognizer?

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    backgroundColor = .clear
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard window != nil, let recognizer else { return leave() }
    // The list's cell, or the page: SwiftUI takes its touches there or above the view itself.
    var host = superview
    while let view = host, !(view is UICollectionViewCell), !(view is UIScrollView), let above = view.superview,
      !(above is UIWindow)
    {
      host = above
    }
    guard recognizer.view !== host else { return }
    leave()
    host?.addGestureRecognizer(recognizer)
  }

  func leave() {
    if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
  }
}

/// A pinch: how far from where it began, and around which point of the view. iOS 17's
/// `MagnifyGesture` says both; before it, SwiftUI says only how far.
struct PinchGesture: UIGestureRecognizerRepresentable {
  let changed: (_ magnification: CGFloat, _ start: CGPoint) -> Void
  let ended: () -> Void

  final class Coordinator { var start = CGPoint.zero }

  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

  func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer { UIPinchGestureRecognizer() }

  func handleUIGestureRecognizerAction(_ pinch: UIPinchGestureRecognizer, context: Context) {
    switch pinch.state {
    case .began:
      context.coordinator.start = context.converter.localLocation
      changed(pinch.scale, context.coordinator.start)
    case .changed: changed(pinch.scale, context.coordinator.start)
    case .ended, .cancelled, .failed: ended()
    default: break
    }
  }
}
