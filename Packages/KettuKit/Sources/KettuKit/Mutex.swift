import Foundation

/// The standard library's `Mutex` needs iOS 18. This one takes its place under the same name, with
/// the parts of it the app uses.
public final class Mutex<Value>: @unchecked Sendable {
  private let lock = NSLock()
  private nonisolated(unsafe) var value: Value

  public init(_ value: consuming sending Value) {
    self.value = value
  }

  public func withLock<Result, E: Error>(
    _ body: (inout Value) throws(E) -> sending Result
  ) throws(E) -> sending Result {
    lock.lock()
    defer { lock.unlock() }
    return try body(&value)
  }
}
