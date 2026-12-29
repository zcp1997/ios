// Run in the iOS 16 simulator by tools/ios16/smoke.sh. A sheet or a pushed page follows its model
// only if SwiftUI reads a binding as it is made, inside the `body` that Perception tracks.
import SwiftUI

final class Model {
  var reads = 0
  var value: Int {
    get {
      reads += 1
      return 0
    }
    set {}
  }
}

let model = Model()
_ = Binding(get: { model.value }, set: { _ in })
let closures = model.reads

model.reads = 0
let state = Binding.constant(model)
_ = state.value
let members = model.reads

print("reads as a binding is made: \(closures) of a closure, \(members) of a member")
exit(closures > 0 && members > 0 ? 0 : 1)
