import SwiftUI

/// A section of a form. iOS 18 takes a form apart into its sections (`Group(sections:)`), which iOS 16
/// cannot, so this section hands itself over in parts: a head, its rows one by one, and its footer.
/// `DeskFormStyle` draws them. A menu, and a list that is no form, takes `SwiftUI.Section`.
struct Section<Header: View, Content: View, Footer: View>: View {
  private let header: Header
  private let content: Content
  private let footer: Footer

  init(
    @ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer
  ) {
    self.header = header()
    self.content = content()
    self.footer = footer()
  }

  var body: some View {
    header.modifier(FormHead())
    content
    if Footer.self != EmptyView.self {
      footer.modifier(FormFoot())
    }
  }
}

extension Section where Footer == EmptyView {
  init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
    self.init(content: content, header: header) { EmptyView() }
  }
}

extension Section where Header == EmptyView {
  init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
    self.init(content: content, header: { EmptyView() }, footer: footer)
  }
}

extension Section where Header == EmptyView, Footer == EmptyView {
  init(@ViewBuilder content: () -> Content) {
    self.init(content: content, header: { EmptyView() }) { EmptyView() }
  }
}

extension Section where Header == Text, Footer == EmptyView {
  init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
    self.init(content: content, header: { Text(title) }) { EmptyView() }
  }

  @_disfavoredOverload init(_ title: String, @ViewBuilder content: () -> Content) {
    self.init(content: content, header: { Text(verbatim: title) }) { EmptyView() }
  }
}

/// The part of a form a view is, told to the form by a trait.
private struct FormHead: ViewModifier {
  // One view whatever the header holds, so an empty one still parts its section from the one before.
  func body(content: Content) -> some View { FormHeadRow(header: content)._trait(FormPartTrait.self, .header) }
}

private struct FormFoot: ViewModifier {
  func body(content: Content) -> some View { FormFootRow(footer: content)._trait(FormPartTrait.self, .footer) }
}

private struct FormHeadRow<Header: View>: View {
  let header: Header
  @Environment(\.formOpens) private var opens

  var body: some View {
    // A stack around it, so the row stays one row when the header has several parts or none.
    VStack(spacing: 0) {
      Group(subviews: header) { parts in
        if parts.isEmpty {
          Color.clear.frame(height: opens ? 10 : 22)
        } else {
          HStack(spacing: 6) { parts }
            .font(Typography.section)
            .foregroundColor(Palette.ink3)
            .textCase(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .padding(EdgeInsets(top: 22, leading: 32, bottom: 8, trailing: 32))
        }
      }
    }
    .formPlainRow(EdgeInsets())
  }
}

private struct FormFootRow<Footer: View>: View {
  let footer: Footer

  var body: some View {
    VStack(spacing: 0) {
      Group(subviews: footer) { parts in
        if !parts.isEmpty {
          VStack(alignment: .leading, spacing: 4) { parts }
            .font(Typography.scaled(13, relativeTo: .footnote))
            .foregroundColor(Palette.ink3)
            .lineSpacing(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 8, leading: 32, bottom: 0, trailing: 32))
        }
      }
    }
    .formPlainRow(EdgeInsets())
  }
}

extension EnvironmentValues {
  /// Whether a section's head is the form's first row, which sits closer to the top.
  @Entry var formOpens = false
}
