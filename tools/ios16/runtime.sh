#!/bin/bash
# Prints the identifier of the iOS 16.4 simulator runtime, once it can be used.
xcrun simctl list runtimes -j | jq -r '.runtimes[]
  | select(.isAvailable and .identifier == "com.apple.CoreSimulator.SimRuntime.iOS-16-4") | .identifier'
