import SwiftUI
import UIKit

// iOS 17 and 18's ways to follow, place and pad a scroll view, under the same names. Each finds the
// `UIScrollView` SwiftUI made and reads or moves it, since iOS 16 has nothing of its own for them.

// MARK: Finding the scroll view

/// Lies behind the view a modifier is on and finds the scroll view that view draws.
private struct ScrollViewSeeker: UIViewRepresentable {
  let found: (UIScrollView) -> Void
  /// Called with the scroll view on each update of the view.
  var updated: ((UIScrollView, _ animated: Bool) -> Void)?

  func makeUIView(context: Context) -> SeekerView { SeekerView() }

  func updateUIView(_ view: SeekerView, context: Context) {
    view.found = found
    view.seek()
    if let updated, let scrollView = view.scrollView {
      updated(scrollView, context.transaction.animation != nil && !context.transaction.disablesAnimations)
    }
  }
}

private final class SeekerView: UIView {
  var found: ((UIScrollView) -> Void)?
  private(set) weak var scrollView: UIScrollView?
  private var tries = 0

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isAccessibilityElement = false
    backgroundColor = .clear
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    tries = 0
    seek()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    seek()
  }

  func seek() {
    guard let window else { return }
    if let scrollView, scrollView.window === window { return }
    if let match = nearest(in: window) {
      scrollView = match
      found?(match)
    } else if tries < 20 {
      // The scroll view may join the window after this view.
      tries += 1
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.seek() }
    }
  }

  /// The smallest scroll view that covers this view, in the closest container that has one.
  private func nearest(in window: UIWindow) -> UIScrollView? {
    let own = convert(bounds, to: window).insetBy(dx: 1, dy: 1)
    guard own.width > 0, own.height > 0 else { return nil }
    var inside: UIView = self
    while let container = inside.superview {
      // A scroll view this view is inside of is the list around it, not the one it belongs to.
      if container is UIScrollView { return nil }
      var best: (view: UIScrollView, area: CGFloat)?
      var queue = container.subviews.filter { $0 !== inside }
      while !queue.isEmpty {
        let view = queue.removeFirst()
        if let scroll = view as? UIScrollView, !(view is UITextView) {
          let frame = scroll.convert(scroll.bounds, to: window)
          let area = frame.width * frame.height
          if frame.contains(own), best.map({ area < $0.area }) ?? true { best = (scroll, area) }
          continue
        }
        queue.append(contentsOf: view.subviews)
      }
      if let best { return best.view }
      inside = container
    }
    return nil
  }
}

extension UIScrollView {
  /// How far the content can move, from its first place to its last.
  fileprivate var travel: (min: CGPoint, max: CGPoint) {
    let inset = adjustedContentInset
    let low = CGPoint(x: -inset.left, y: -inset.top)
    return (
      low,
      CGPoint(
        x: max(low.x, contentSize.width + inset.right - bounds.width),
        y: max(low.y, contentSize.height + inset.bottom - bounds.height))
    )
  }

  /// Whether a finger moves it, or it still glides from one.
  fileprivate var isHeld: Bool { isTracking || isDragging || isDecelerating }

  /// Whether an animated move runs. Public since iOS 17.4; before it UIKit keeps it to itself.
  var isGliding: Bool {
    if #available(iOS 17.4, *) { return isScrollAnimating }
    let key = "_isAnimatingScroll"
    return responds(to: NSSelectorFromString(key)) && value(forKey: key) as? Bool == true
  }
}

// MARK: Following it

struct ScrollGeometry: Equatable {
  var contentOffset: CGPoint
  var contentSize: CGSize
  var contentInsets: EdgeInsets
  var containerSize: CGSize

  /// The part of the content on screen.
  var visibleRect: CGRect {
    CGRect(
      x: contentOffset.x + contentInsets.leading, y: contentOffset.y + contentInsets.top,
      width: max(0, containerSize.width - contentInsets.leading - contentInsets.trailing),
      height: max(0, containerSize.height - contentInsets.top - contentInsets.bottom))
  }

  init(_ view: UIScrollView) {
    let inset = view.adjustedContentInset
    contentOffset = view.contentOffset
    contentSize = view.contentSize
    contentInsets = EdgeInsets(top: inset.top, leading: inset.left, bottom: inset.bottom, trailing: inset.right)
    containerSize = view.bounds.size
  }
}

enum ScrollPhase {
  case idle, tracking, interacting, decelerating, animating
  var isScrolling: Bool { self != .idle }
}

extension View {
  func onScrollGeometryChange<T: Equatable>(
    for type: T.Type, of transform: @escaping (ScrollGeometry) -> T, action: @escaping (_ old: T, _ new: T) -> Void
  ) -> some View {
    modifier(GeometryWatch(transform: transform, action: action))
  }

  func onScrollPhaseChange(_ action: @escaping (_ old: ScrollPhase, _ new: ScrollPhase) -> Void) -> some View {
    modifier(PhaseWatch(action: action))
  }

  /// Whether at least `threshold` of the view is on screen.
  func onScrollVisibilityChange(threshold: Double = 0.5, _ action: @escaping (Bool) -> Void) -> some View {
    modifier(VisibilityWatch(threshold: threshold, action: action))
  }
}

private struct GeometryWatch<T: Equatable>: ViewModifier {
  let transform: (ScrollGeometry) -> T
  let action: (T, T) -> Void
  @State private var watcher = Watcher()

  func body(content: Content) -> some View {
    watcher.transform = transform
    watcher.action = action
    return content.background(ScrollViewSeeker(found: { [watcher] in watcher.follow($0) }))
  }

  final class Watcher {
    var transform: ((ScrollGeometry) -> T)?
    var action: ((T, T) -> Void)?
    private var last: T?
    private var due = false
    private var kept: [NSKeyValueObservation] = []

    nonisolated init() {}

    func follow(_ view: UIScrollView) {
      kept = [
        view.observe(\.contentOffset) { [weak self] view, _ in MainActor.assumeIsolated { self?.moved(view) } },
        view.observe(\.contentSize) { [weak self] view, _ in MainActor.assumeIsolated { self?.moved(view) } },
        view.observe(\.contentInset) { [weak self] view, _ in MainActor.assumeIsolated { self?.moved(view) } },
        view.observe(\.bounds) { [weak self] view, _ in MainActor.assumeIsolated { self?.moved(view) } },
      ]
      moved(view)
    }

    /// A finger's moves are told at once. The rest may come from inside a view update, where state
    /// must not change, so they are told right after it.
    private func moved(_ view: UIScrollView) {
      if view.isTracking || view.isDecelerating { return tell(view) }
      guard !due else { return }
      due = true
      DispatchQueue.main.async { [weak self, weak view] in
        guard let self else { return }
        due = false
        if let view { tell(view) }
      }
    }

    private func tell(_ view: UIScrollView) {
      guard let transform else { return }
      let next = transform(ScrollGeometry(view))
      let old = last ?? next
      guard last == nil || old != next else { return }
      last = next
      action?(old, next)
    }
  }
}

private struct PhaseWatch: ViewModifier {
  let action: (ScrollPhase, ScrollPhase) -> Void
  @State private var watcher = Watcher()

  func body(content: Content) -> some View {
    watcher.action = action
    return content
      .background(ScrollViewSeeker(found: { [watcher] in watcher.follow($0) }))
      .onDisappear { [watcher] in watcher.rest() }
  }

  final class Watcher: NSObject {
    var action: ((ScrollPhase, ScrollPhase) -> Void)?
    private var phase = ScrollPhase.idle
    private weak var view: UIScrollView?
    private var link: CADisplayLink?

    nonisolated override init() { super.init() }

    func follow(_ next: UIScrollView) {
      view?.panGestureRecognizer.removeTarget(self, action: #selector(panned))
      view = next
      next.panGestureRecognizer.addTarget(self, action: #selector(panned))
    }

    @objc private func panned(_ pan: UIPanGestureRecognizer) {
      if pan.state == .began || pan.state == .changed { set(.interacting) }
      guard link == nil else { return }
      // Nothing tells when the glide ends, short of being the scroll view's delegate.
      let link = CADisplayLink(target: WeakTick(self), selector: #selector(WeakTick.tick))
      link.add(to: .main, forMode: .common)
      self.link = link
    }

    fileprivate func check() {
      guard let view, view.window != nil else { return rest() }
      if view.isDecelerating {
        set(.decelerating)
      } else if view.isTracking || view.isDragging {
        set(.interacting)
      } else {
        rest()
      }
    }

    func rest() {
      link?.invalidate()
      link = nil
      set(.idle)
    }

    private func set(_ next: ScrollPhase) {
      guard next != phase else { return }
      let old = phase
      phase = next
      action?(old, next)
    }
  }

  /// A display link keeps its target, which would keep the watcher.
  private final class WeakTick: NSObject {
    private weak var watcher: Watcher?
    init(_ watcher: Watcher) { self.watcher = watcher }

    @objc func tick(_ link: CADisplayLink) {
      if let watcher { watcher.check() } else { link.invalidate() }
    }
  }
}

private struct VisibilityWatch: ViewModifier {
  let threshold: Double
  let action: (Bool) -> Void
  @State private var shown = false

  func body(content: Content) -> some View {
    content
      .onGeometryChange(for: Bool.self) { [threshold] in
        let frame = $0.frame(in: .global)
        guard frame.width > 0, frame.height > 0 else { return false }
        let seen = frame.intersection(UIScreen.main.bounds)
        guard !seen.isNull else { return false }
        return seen.width * seen.height >= frame.width * frame.height * threshold
      } action: {
        tell($0)
      }
      .onDisappear { tell(false) }
  }

  private func tell(_ now: Bool) {
    guard now != shown else { return }
    shown = now
    action(now)
  }
}

// MARK: Moving it

/// Where a scroll view goes when asked. It does not say where the scroll view is.
struct ScrollPosition: Equatable {
  fileprivate enum Goal: Equatable {
    case edge(Edge)
    case point(CGPoint)
    case x(CGFloat)
    case y(CGFloat)
  }

  fileprivate var goal: Goal
  fileprivate var turn = 0

  init(edge: Edge) { goal = .edge(edge) }

  mutating func scrollTo(edge: Edge) { ask(.edge(edge)) }
  mutating func scrollTo(point: CGPoint) { ask(.point(point)) }
  mutating func scrollTo(x: CGFloat) { ask(.x(x)) }
  mutating func scrollTo(y: CGFloat) { ask(.y(y)) }

  private mutating func ask(_ next: Goal) {
    goal = next
    turn += 1
  }
}

extension View {
  func scrollPosition(_ position: Binding<ScrollPosition>) -> some View {
    modifier(PositionMover(position: position.wrappedValue))
  }
}

private struct PositionMover: ViewModifier {
  let position: ScrollPosition
  @State private var done = Done()

  final class Done {
    var turn = 0
    nonisolated init() {}
  }

  func body(content: Content) -> some View {
    content.background(ScrollViewSeeker(found: { _ in }, updated: move))
  }

  private func move(_ view: UIScrollView, animated: Bool) {
    guard position.turn != done.turn else { return }
    done.turn = position.turn
    // The content takes its new size after this update.
    DispatchQueue.main.async { [weak view, position] in
      guard let view else { return }
      let (low, high) = view.travel
      var to = view.contentOffset
      switch position.goal {
      case .edge(.top): to.y = low.y
      case .edge(.bottom): to.y = high.y
      case .edge(.leading): to.x = low.x
      case .edge(.trailing): to.x = high.x
      case .point(let point): to = CGPoint(x: low.x + point.x, y: low.y + point.y)
      case .x(let x): to.x = low.x + x
      case .y(let y): to.y = low.y + y
      }
      to = CGPoint(x: min(high.x, max(low.x, to.x)), y: min(high.y, max(low.y, to.y)))
      view.setContentOffset(to, animated: animated)
    }
  }
}

enum ScrollAnchorRole { case initialOffset, sizeChanges, alignment }

extension View {
  func defaultScrollAnchor(_ anchor: UnitPoint?) -> some View {
    modifier(AnchorKeeper(initial: anchor, growing: anchor))
  }

  /// Content shorter than the scroll view stays at the top on iOS 16, so `.alignment` changes nothing.
  @ViewBuilder func defaultScrollAnchor(_ anchor: UnitPoint?, for role: ScrollAnchorRole) -> some View {
    switch role {
    case .initialOffset: modifier(AnchorKeeper(initial: anchor, growing: nil))
    case .sizeChanges: modifier(AnchorKeeper(initial: nil, growing: anchor))
    case .alignment: self
    }
  }
}

/// Opens a scroll view at an end, and keeps it there while its content grows.
private struct AnchorKeeper: ViewModifier {
  let initial: UnitPoint?
  let growing: UnitPoint?
  @State private var keeper = Keeper()

  func body(content: Content) -> some View {
    keeper.initial = initial
    keeper.growing = growing
    return content.background(ScrollViewSeeker(found: { [keeper] in keeper.follow($0) }))
  }

  final class Keeper {
    var initial: UnitPoint?
    var growing: UnitPoint?
    private var kept: NSKeyValueObservation?
    /// Until when the first layout may still be growing.
    private var opening = Date.distantPast
    private var began = false

    nonisolated init() {}

    func follow(_ view: UIScrollView) {
      if !began {
        began = true
        opening = .now + 0.6
        place(view, initial)
      }
      kept = view.observe(\.contentSize, options: [.old, .new]) { [weak self] view, change in
        MainActor.assumeIsolated { self?.grew(view, from: change.oldValue ?? .zero) }
      }
    }

    private func grew(_ view: UIScrollView, from old: CGSize) {
      guard old != view.contentSize, !view.isHeld else { return }
      if Date.now < opening, let initial { return place(view, initial) }
      guard let growing else { return }
      let inset = view.adjustedContentInset
      let end = CGPoint(
        x: old.width + inset.right - view.bounds.width, y: old.height + inset.bottom - view.bounds.height)
      let wasAtEnd =
        growing.x == 1 && view.contentOffset.x >= end.x - 2 || growing.y == 1 && view.contentOffset.y >= end.y - 2
      if wasAtEnd { place(view, growing) }
    }

    private func place(_ view: UIScrollView, _ anchor: UnitPoint?) {
      guard let anchor else { return }
      let (low, high) = view.travel
      var to = view.contentOffset
      if anchor.y == 1 { to.y = high.y }
      if anchor.x == 1 { to.x = high.x }
      guard to != view.contentOffset, to.x >= low.x, to.y >= low.y else { return }
      view.contentOffset = to
    }
  }
}

// MARK: Its room

enum ContentMarginPlacement { case automatic, scrollContent, scrollIndicators }

extension View {
  /// The room around a scroll view's content. Less than none, which iOS 17 takes from the system's
  /// own margin, is none here.
  func contentMargins(
    _ edges: Edge.Set, _ length: CGFloat?, for placement: ContentMarginPlacement = .automatic
  ) -> some View {
    modifier(EdgeRoom(edges: edges, length: max(0, length ?? 0)))
  }

  /// Lets a row of cards run past the scroll view's sides.
  func scrollClipDisabled(_ disabled: Bool = true) -> some View {
    background(
      ScrollViewSeeker(found: { $0.clipsToBounds = !disabled }, updated: { view, _ in view.clipsToBounds = !disabled }))
  }

  /// The space between a list's sections: iOS 16 has only the height of their headers.
  func listSectionSpacing(_ spacing: CGFloat) -> some View {
    environment(\.defaultMinListHeaderHeight, spacing)
  }
}

struct EdgeRoom: ViewModifier {
  let edges: Edge.Set
  let length: CGFloat

  // The edges are the same for a view's whole life, so its identity does not change with them.
  func body(content: Content) -> some View {
    content
      .modifier(Room(edge: .top, length: edges.contains(.top) ? length : nil))
      .modifier(Room(edge: .bottom, length: edges.contains(.bottom) ? length : nil))
      .modifier(SideRoom(edge: .leading, length: edges.contains(.leading) ? length : nil))
      .modifier(SideRoom(edge: .trailing, length: edges.contains(.trailing) ? length : nil))
  }

  private struct Room: ViewModifier {
    let edge: VerticalEdge
    let length: CGFloat?

    func body(content: Content) -> some View {
      if let length {
        content.safeAreaInset(edge: edge, spacing: 0) {
          Color.clear.frame(height: length).allowsHitTesting(false).accessibilityHidden(true)
        }
      } else {
        content
      }
    }
  }

  private struct SideRoom: ViewModifier {
    let edge: HorizontalEdge
    let length: CGFloat?

    func body(content: Content) -> some View {
      if let length {
        content.safeAreaInset(edge: edge, spacing: 0) {
          Color.clear.frame(width: length).allowsHitTesting(false).accessibilityHidden(true)
        }
      } else {
        content
      }
    }
  }
}
