# SoundGate

SoundGate is a native macOS per-application audio routing console. It is structured as a SwiftUI control plane around CoreAudio discovery, per-process mixer state, output routing, and call-processing presets.

## Current Build

- Native SwiftUI macOS app built with Swift Package Manager.
- Per-app volume, mute, route, and EQ preset controls.
- Routing matrix for assigning apps to output destinations.
- CoreAudio reachability check with an explicit virtual-driver status.
- Driver install callout that reveals `DriverKit/SoundGateDriver.pkg` when a signed package is available.
- Tests covering mixer state behavior.

## Driver Boundary

macOS does not expose public APIs that let an ordinary sandboxed GUI app intercept and reroute all process audio by PID. Full system-wide capture and routing requires a signed virtual audio driver or system extension, an installer, entitlements, and user approval. This repo keeps that boundary explicit:

- `CoreAudioRoutingService` owns device discovery and future driver integration.
- `MixerStore` owns app-facing state transitions.
- The SwiftUI surface remains independent of the driver implementation.

## Driver Installer

The app looks for a signed installer at:

```text
DriverKit/SoundGateDriver.pkg
```

Until that package exists, the driver action opens the `DriverKit/` folder and tells the user that the installer is not packaged yet. A production build must add the signed DriverKit/CoreAudio plug-in target and package output there.

## Build

```bash
swift build
swift test
./script/build_and_run.sh --verify
```
