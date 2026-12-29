import KettuKit
import SwiftUI

// MARK: A view's parts

/// The parts of a view handed over one by one, as iOS 18's `Group(subviews:)` hands them.
nonisolated struct SubviewsCollection: RandomAccessCollection {
  fileprivate let parts: [Subview]

  var startIndex: Int { parts.startIndex }
  var endIndex: Int { parts.endIndex }
  subscript(position: Int) -> Subview { parts[position] }
}

extension SubviewsCollection: View {
  var body: some View { ForEach(parts) { $0 } }
}

nonisolated struct Subview: Identifiable {
  let id: AnyHashable
  fileprivate let child: _VariadicView.Children.Element

  var containerValues: Values { Values(child: child) }

  struct Values {
    fileprivate let child: _VariadicView.Children.Element
    var formBare: Bool { child[FormBareTrait.self] }
    var formFootnote: Bool { child[FormFootnoteTrait.self] }
    var formPart: FormPartTrait.Part { child[FormPartTrait.self] }
    var formRowInsets: EdgeInsets? { child[FormRowInsetsTrait.self] }
    var formRowFill: Color? { child[FormRowFillTrait.self] }
  }
}

extension Subview: View {
  var body: some View { child }
}

struct SubviewReader<Base: View, Result: View>: View {
  let base: Base
  let transform: (SubviewsCollection) -> Result

  var body: some View {
    _VariadicView.Tree(Root(transform: transform)) { base }
  }

  private struct Root: _VariadicView.MultiViewRoot {
    let transform: (SubviewsCollection) -> Result

    func body(children: _VariadicView.Children) -> some View {
      WithPerceptionTracking { transform(SubviewsCollection(parts: children.map { Subview(id: $0.id, child: $0) })) }
    }
  }
}

extension Group where Content: View {
  init<Base: View, Result: View>(
    subviews base: Base, @ViewBuilder transform: @escaping (SubviewsCollection) -> Result
  ) where Content == SubviewReader<Base, Result> {
    self.init { SubviewReader(base: base, transform: transform) }
  }
}

nonisolated struct FormBareTrait: _ViewTraitKey { static let defaultValue = false }
nonisolated struct FormFootnoteTrait: _ViewTraitKey { static let defaultValue = false }
nonisolated struct FormRowInsetsTrait: _ViewTraitKey { static var defaultValue: EdgeInsets? { nil } }
nonisolated struct FormRowFillTrait: _ViewTraitKey { static var defaultValue: Color? { nil } }
/// A form's section as the form takes it apart: which part of it a view is.
nonisolated struct FormPartTrait: _ViewTraitKey {
  enum Part { case row, header, footer }
  static let defaultValue = Part.row
}

/// The names `containerValue(_:_:)` takes, each a trait of its own.
struct ContainerValues {
  var formBare: FormBareTrait.Type { FormBareTrait.self }
  var formFootnote: FormFootnoteTrait.Type { FormFootnoteTrait.self }
  var formRowInsets: FormRowInsetsTrait.Type { FormRowInsetsTrait.self }
  var formRowFill: FormRowFillTrait.Type { FormRowFillTrait.self }
}

extension View {
  func containerValue<K: _ViewTraitKey>(_ key: KeyPath<ContainerValues, K.Type>, _ value: K.Value) -> some View {
    _trait(K.self, value)
  }
}
