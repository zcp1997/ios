import SwiftUI
import UIKit

extension UIView {
  /// The frame of the keyboard's layout guide, without height at the bottom while no keyboard is up.
  /// Before iOS 17 the guide then stands on the safe area and cannot be told not to.
  var keyboardGuideFrame: CGRect {
    let frame = keyboardLayoutGuide.layoutFrame
    if #available(iOS 17.0, *) { return frame }
    guard frame.height <= safeAreaInsets.bottom + 0.5 else { return frame }
    return CGRect(x: frame.minX, y: bounds.height, width: frame.width, height: 0)
  }
}

extension View {
  /// Goes right before `.ignoresSafeArea(.keyboard, edges: .bottom)` on a page that makes its own room
  /// for the keyboard. iOS 16 measures such a page in what the keyboard leaves, though it draws it in
  /// all of the screen. The composer over its room for the keyboard can be taller than that: the page is
  /// then centered on what is left, so its top moves up, and it ends as much too high at the bottom.
  /// This page takes the height it is offered instead, and has all of its room once it is drawn.
  @ViewBuilder func fitsOverKeyboard() -> some View {
    if #available(iOS 18.0, *) {
      self
    } else {
      frame(minHeight: 0, maxHeight: .infinity, alignment: .bottom)
    }
  }
}
