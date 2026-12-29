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
