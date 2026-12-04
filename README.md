# linux-nx

Mainline-based Linux for the Nintendo Switch (Erista, Tegra X1), with the fixes that
[VibeOS](https://github.com/pulpoff/vibeos) needs to run on it: the display, the GM20B GPU on
nouveau and NVK, Wi-Fi, Bluetooth, the Joy-Cons on the rails and detached, the accelerometer and
suspend of the panel.

This repository holds **patches, not the kernel tree**. The base is
[l4t-community's linux-nx](https://gitlab.com/l4t-community/kernel/linux-nx) at the commit named in
[`BASE`](BASE); [`patches/`](patches/) are our changes on top, in file-name order, each as a
`git apply`-able diff with its own explanation. The CI builds the result and publishes it as a
pre-release.

## Build

```sh
./build.sh                 # Image, tegra210-odin.dtb, modules-<release>.tar, config-<release>, SOURCE, SHA256SUMS in ./out
OUT=/path JOBS=8 ./build.sh
```

Needs git, make, clang 18 with ld.lld, and the usual kernel build tools. On an x86 host also
`CROSS_COMPILE=aarch64-linux-gnu-`. The first run fetches the base commit (about 200 MB, shallow).
`SOURCE` in the output names the base and the SHA-256 of every patch.

## What is not here

- **The boot chain.** The Switch starts Linux through [hekate](https://github.com/CTCaer/hekate)
  in its L4T mode, with Arm Trusted Firmware (BL31) and U-Boot (BL33) from Switchroot. Neither is
  part of this repository.
- **Firmware.** GPU, xusb and Wi-Fi firmware come from `linux-firmware`. The Bluetooth patch file
  (`BCM4356A3.hcd`) is Broadcom's and is not redistributed here; the user takes it from their own
  Switchroot Android image.
- **A root file system.** VibeOS provides it.

## Patches

| | |
|---|---|
| 0001–0004 | Tegra210 watchdog timer binding; `r2p` and PMC fixes (reboot into the bootloader, RCM armed); EMC clock source switch |
| 0005–0009 | DSI and display controller bring-up on the 6.2" panel |
| 0010–0011 | GM20B PMU: log the falcon on halt; pass the PMU clock rate |
| 0012 | Joy-Con detect lines left free for the serdev driver |
| 0013–0014 | panel: display on after init; panel ID from the bootloader on power-off |
| 0015–0016 | Joy-Con pairing slots for Bluetooth; `hid-nintendo` built in |

Patches that fix a bug in the base are meant for l4t-community or the Linux kernel; they stay here
until they land there.

## Licence

The patches are under the licence of the file they change: GPL-2.0-only, as the Linux kernel.
