// Observation needs iOS 17. Every file that imports KettuKit gets its replacement with it, as every
// file that imports SwiftUI got Observation.
@_exported import Perception

/// The library's own `WithPerceptionTracking`, where the app has one of the same name for views.
public typealias PerceptionTracking<Content> = WithPerceptionTracking<Content>
