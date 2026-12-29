import SwiftUI

// The labels and buttons of iOS 17 that take a kit icon, for iOS 16.

extension Label where Title == Text, Icon == Image {
  init(_ title: LocalizedStringKey, image: ImageResource) {
    self.init {
      Text(title)
    } icon: {
      Image(image)
    }
  }

  @_disfavoredOverload
  init<S: StringProtocol>(_ title: S, image: ImageResource) {
    self.init {
      Text(title)
    } icon: {
      Image(image)
    }
  }
}

extension Button where Label == SwiftUI.Label<Text, Image> {
  init(_ title: LocalizedStringKey, image: ImageResource, role: ButtonRole? = nil, action: @escaping () -> Void) {
    self.init(role: role, action: action) { SwiftUI.Label(title, image: image) }
  }

  @_disfavoredOverload
  init<S: StringProtocol>(_ title: S, image: ImageResource, role: ButtonRole? = nil, action: @escaping () -> Void) {
    self.init(role: role, action: action) { SwiftUI.Label(title, image: image) }
  }
}
