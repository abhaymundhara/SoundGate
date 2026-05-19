# SoundGate DriverKit Package

Build the local SoundGate HAL driver installer with:

```bash
./script/build_driver_pkg.sh
```

That produces:

```text
DriverKit/SoundGateDriver.pkg
```

The package installs `SoundGate.driver` into:

```text
/Library/Audio/Plug-Ins/HAL/
```

This is the first installable HAL driver lane. It is a virtual CoreAudio output plug-in scaffold, not the full per-PID routing engine yet.

To install it manually:

```bash
open DriverKit/SoundGateDriver.pkg
```

The app also opens this package directly when it is bundled.
