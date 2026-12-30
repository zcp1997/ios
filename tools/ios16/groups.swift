// Fails when the compiler loses what the tasks of a group return, as Swift 6.3 and 6.4 can in an
// optimised build: https://github.com/swiftlang/swift/issues/94708. A session then did not open,
// since the answer to its second request was gone. Built with the flags the IPA is built with.

struct Refused: Error {}

enum Value: Sendable { case null, int(Int), object([String: Value]) }

actor Channel {
  private var waiting: [Int: CheckedContinuation<Value, any Error>] = [:]

  /// Answers once both calls of a pair are here.
  func call(_ id: Int) async throws -> Value {
    try await withCheckedThrowingContinuation { pending in
      waiting[id] = pending
      guard waiting.count == 2 else { return }
      let both = waiting
      waiting = [:]
      Task { for (id, pending) in both { pending.resume(returning: .object(["id": .int(id)])) } }
    }
  }

  func pair(_ first: Int) async -> Int {
    await withTaskGroup(of: (Int, Result<Value, any Error>).self) { group in
      for offset in 0..<2 {
        group.addTask {
          do {
            return (offset, .success(try await self.call(first + offset)))
          } catch {
            return (offset, .failure(error))
          }
        }
      }
      var offsets: Set<Int> = []
      for await (offset, _) in group { offsets.insert(offset) }
      return offsets.count
    }
  }

  func read(_ number: Int) async throws -> [Int] {
    await Task.yield()
    if number < 0 { throw Refused() }
    return [number]
  }

  func named(_ names: [String]) async -> Set<String> {
    await withTaskGroup(of: (String, Result<[Int], any Error>).self) { group in
      for (index, name) in names.enumerated() {
        group.addTask {
          do {
            guard index % 2 == 0 else { return (name, .success(try await self.read(index))) }
            return (name, .success(try await self.read(index + 1)))
          } catch {
            return (name, .failure(error))
          }
        }
      }
      var found: Set<String> = []
      for await (name, _) in group { found.insert(name) }
      return found
    }
  }
}

@main struct Groups {
  static func main() async {
    let channel = Channel()
    let names = (0..<4).map { "a name too long to be kept in place \($0)" }
    for round in 0..<200 {
      let pair = await channel.pair(round * 2)
      let named = await channel.named(names)
      guard pair == 2, named == Set(names) else {
        fatalError("round \(round): \(pair) of 2 answers, \(named.count) of 4 names")
      }
    }
    print("task groups keep their results")
  }
}
