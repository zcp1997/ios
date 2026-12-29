#!/bin/bash
# For CI's Intel machines alone: libdatachannel has nothing for them but the iPhone's own build, so
# a build that runs on the machine itself takes a peer system that never connects. The IPA is built
# without this script. It changes the checkout; do not commit what it leaves.
set -euo pipefail
cd "$(dirname "$0")/../../Packages/KettuKit"
[ "${CI:-}" = true ] || { echo "only for CI"; exit 1; }

sed -i '' -e '/libdatachannel/d' Package.swift
rm Tests/KettuKitTests/P2PAndStatsTests.swift
cat > Sources/KettuP2P/LibDataChannelPeerSystem.swift <<'SWIFT'
import Foundation
import KettuKit

public final class LibDataChannelPeerSystem: PeerSystem {
  private let servers: @Sendable () async -> [String]

  public init(stunServers: @escaping @Sendable () async -> [String]) { servers = stunServers }

  public func stunServers() async -> [String] { await servers() }

  public func createPeerConnection(iceServers: [String]) throws -> any PeerConnection {
    throw CocoaError(.featureUnsupported)
  }
}
SWIFT
