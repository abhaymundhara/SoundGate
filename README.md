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

Build the local driver package:

```bash
./script/build_driver_pkg.sh
```

Install it:

```bash
open DriverKit/SoundGateDriver.pkg
```

The package installs the HAL plug-in at:

```text
/Library/Audio/Plug-Ins/HAL/SoundGate.driver
```

The package is ad-hoc signed and unsigned at the package layer for local development. A production build still needs Developer ID signing and notarization.

This driver build exposes the SoundGate virtual output device. It does **not** yet implement the backend that receives per-app volume/route commands from the SwiftUI app and applies them during HAL IO callbacks.

## Build

```bash
swift build
swift test
./script/build_and_run.sh --verify
```
