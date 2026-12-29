import KettuKit
import SwiftUI
import UIKit

// Views and modifiers of iOS 17 and 18 under the same names, for iOS 16.

/// An empty page: its icon and title, a line under them and its buttons.
struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View {
  private let label: Label
  private let description: Description
  private let actions: Actions

  init(
    @ViewBuilder label: () -> Label,
    @ViewBuilder description: () -> Description = { EmptyView() },
    @ViewBuilder actions: () -> Actions = { EmptyView() }
  ) {
    self.label = label()
    self.description = description()
    self.actions = actions()
  }

  var body: some View {
    VStack(spacing: 16) {
      VStack(spacing: 8) {
        label.labelStyle(UnavailableLabel())
        description.font(.subheadline).foregroundColor(.secondary)
      }
      VStack(spacing: 12) { actions }.font(.subheadline)
    }
    .multilineTextAlignment(.center)
    .padding(.horizontal, 32)
    .padding(.vertical, 16)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

private struct UnavailableLabel: LabelStyle {
  func makeBody(configuration: Configuration) -> some View {
    VStack(spacing: 12) {
      configuration.icon.font(.system(size: 44)).foregroundColor(.secondary)
      configuration.title.font(.title2.bold())
    }
  }
}

extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
  init(_ title: LocalizedStringKey, image: ImageResource, description: Text? = nil) {
    self.init {
      SwiftUI.Label {
        Text(title)
      } icon: {
        Image(uiImage: UIImage(resource: image)).renderingMode(.template)
      }
    } description: {
      description
    }
  }
}

extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text, Actions == EmptyView {
  static func search(text: String) -> Self {
    Self {
      SwiftUI.Label("No results", systemImage: "magnifyingglass")
    } description: {
      Text(verbatim: text)
    }
  }
}

extension View {
  func toolbarVisibility(_ visibility: Visibility, for bar: ToolbarPlacement) -> some View {
    toolbar(visibility, for: bar)
  }

  func toolbarBackgroundVisibility(_ visibility: Visibility, for bar: ToolbarPlacement) -> some View {
    toolbarBackground(visibility, for: bar)
  }

  /// Draws what is inside as one when its place or size moves.
  func geometryGroup() -> some View { transformEffect(.identity) }

  /// Names the space for `.named(_:)` to find.
  @ViewBuilder func coordinateSpace(_ space: CoordinateSpace) -> some View {
    if case .named(let name) = space { coordinateSpace(name: name) } else { self }
  }

  /// The color behind a page of a navigation stack.
  func containerBackground(_ color: Color, for container: PageContainer) -> some View {
    background(color.ignoresSafeArea())
  }

  func safeAreaPadding(_ edges: Edge.Set, _ length: CGFloat) -> some View {
    modifier(EdgeRoom(edges: edges, length: length))
  }
}

enum PageContainer { case navigation }

extension Text {
  /// Text in a color that is still a `Text`, to join with others.
  func foregroundStyle(_ color: Color) -> Text { foregroundColor(color) }
}

extension Color {
  /// `ShapeStyle` has it for views; joined `Text` takes only a color.
  static let tertiary = Color(uiColor: .tertiaryLabel)

  enum MixSpace { case device, perceptual }
}

extension EnvironmentValues {
  /// Goes up with the theme's colors. iOS 16 resolves a color again when the environment changes.
  @Entry var themeTurn = 0
}

extension Color {
  /// A color between two, in each appearance.
  func mix(with other: Color, by fraction: Double, in space: MixSpace = .perceptual) -> Color {
    let from = UIColor(self)
    let to = UIColor(other)
    let share = CGFloat(min(1, max(0, fraction)))
    return Color(
      uiColor: UIColor { @Sendable traits in
        var a: (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var b: (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        from.resolvedColor(with: traits).getRed(&a.0, green: &a.1, blue: &a.2, alpha: &a.3)
        to.resolvedColor(with: traits).getRed(&b.0, green: &b.1, blue: &b.2, alpha: &b.3)
        return UIColor(
          red: a.0 + (b.0 - a.0) * share, green: a.1 + (b.1 - a.1) * share, blue: a.2 + (b.2 - a.2) * share,
          alpha: a.3 + (b.3 - a.3) * share)
      })
  }
}

// MARK: Room at the edges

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
