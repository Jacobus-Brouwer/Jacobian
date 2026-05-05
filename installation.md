# Installation Guide

This is not a Gentoo installation guide — the [Gentoo Handbook](https://wiki.gentoo.org/wiki/Handbook:AMD64) covers that thoroughly. This document covers only the things that aren't in the wiki, or where the wiki assumes X11 and you're going Wayland-only.

---

## Before You Start

Follow the Gentoo Handbook up to and including the kernel configuration step. Then come back here.

---

## Kernel Configuration

The handbook will have you configure and compile a kernel. A few things that aren't obvious:

**NVMe must be built-in:**
```
Device Drivers → NVME Support → NVM Express block device [built-in, not module]
```
If this is `=m` the kernel cannot find the root partition and will panic. There is no error message that makes this obvious.

**DRM and i915 must be built-in for early KMS:**
```
Device Drivers → Graphics support → Direct Rendering Manager [built-in]
Device Drivers → Graphics support → Intel 8xx/9xx/G3x/G4x/HD Graphics [built-in]
```
`make oldconfig` will silently revert `i915` to `=m` if `DRM` is `=m`. Set both together:
```bash
scripts/config --set-val CONFIG_DRM y
scripts/config --set-val CONFIG_DRM_I915 y
make oldconfig
```

**On kernel 7.0+**, `PREEMPT_VOLUNTARY` is removed. `make oldconfig` will auto-select `PREEMPT` (full). Switch to `PREEMPT_LAZY` for better desktop latency — it's under General Setup, not Processor type.

---

## Critical GRUB Parameters (ASUS Vivobook K5504VN)

Add these to `GRUB_CMDLINE_LINUX_DEFAULT` in `/etc/default/grub`:
```
i915.enable_guc=0 i915.enable_dc=0 i915.nuclear_pageflip=0
```

Without these the system will hard freeze under niri. No warning, no recovery. Always verify these survive after `grub-mkconfig`.

---

## make.conf

For a Wayland-only system, the most important flags:
```
USE="wayland -X pipewire dbus screencast"
VIDEO_CARDS="intel"
```

`-X` aggressively removes X11 dependencies system-wide. Some packages will need individual USE flag overrides — deal with them as they come up via `--autounmask-write`.

For the i7-13700H specifically:
```
COMMON_FLAGS="-march=raptorlake -O2 -pipe"
```

Keep `MAKEOPTS="-j16"` for most packages but override for memory-intensive ones. LLVM, Mesa, and Qt6 will OOM on 16GB with full parallelism:
```bash
emerge --jobs=2 --load-average=4 <package>
```

---

## Initramfs

Use genkernel. The firmware situation is non-obvious on Wayland-only Gentoo.

**Build without firmware:**
```bash
genkernel --all-ramdisk-modules --no-firmware initramfs
```

**Then inject firmware manually** using the script in `etc/genkernel.d/firmware.sh`. Copy it to `/etc/genkernel.d/` and run it after every genkernel build. It injects iwlwifi, i2c, SOF audio, and i915 DMC firmware.

**Naming quirk:** genkernel outputs `initramfs-<version>-gentoo.img` but GRUB expects `initramfs-<version>-gentoo-x86_64.img`. Copy after every build:
```bash
cp /boot/initramfs-<version>-gentoo.img /boot/initramfs-<version>-gentoo-x86_64.img
```
Then run the firmware script targeting the `x86_64` file.

---

## Session Setup

The handbook assumes you're installing a display manager. Don't. Launch niri directly from `.zprofile`:

```bash
export XDG_RUNTIME_DIR=/run/user/1000
export LIBSEAT_BACKEND=seatd

if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    exec dbus-run-session niri --session
fi
```

`XDG_RUNTIME_DIR` must be set manually. elogind does not create it when using `su -` to log in on the TTY.

`dbus-run-session` is required — niri without it will fail to start various services including pipewire.

---

## seatd

seatd needs the `server` USE flag or the server binary won't be installed:
```
/etc/portage/package.use/seatd:
sys-auth/seatd server
```

Add `seatd` to the boot runlevel:
```bash
rc-update add seatd boot
```

Add your user to the `seat` group:
```bash
usermod -aG seat,input,video,render <user>
```

---

## Audio (SOF)

The K5504VN uses Intel SOF firmware. Install `media-libs/alsa-lib` and `sys-firmware/sof-firmware`. Add to `/etc/modules-load.d/audio.conf`:
```
snd_sof_pci_intel_tgl
```

SOF firmware must be injected into the initramfs — the firmware script handles this.

---

## DMS (DankMaterialShell)

DMS is not supported on Gentoo. These fixes are required:

**1. Build Quickshell from source** — see the main README for the cmake command. The `PATH` must include `/usr/lib64/qt6/libexec` for `qmlimportscanner` to be found.

**2. Comment out Quickshell.I3 imports** — DMS ships QML files that import `Quickshell.I3` which is X11/i3 IPC. On Wayland-only this crashes Quickshell with no useful error. Find and comment out every `Quickshell.I3` import:
```bash
grep -r "Quickshell.I3" /usr/local/share/quickshell/dms/
```

**3. After any Qt6 upgrade**, rebuild Quickshell. The compiled binary links against specific Qt6 symbols that change between versions.

---

## OpenRC Services

Minimum services needed for this setup:

**boot runlevel:** `elogind`, `seatd`, `modules`, `fsck`, `localmount`, `loopback`, `hostname`, `hwclock`, `bootmisc`, `sysctl`, `swap`, `seedrng`, `systemd-tmpfiles-setup`

**default runlevel:** `dbus`, `NetworkManager`, `seatd`, `power-profiles-daemon`, `tailscale` (if used)

Enable parallel boot in `/etc/rc.conf`:
```
rc_parallel="YES"
```

---

## Power Profiles

Install `sys-power/power-profiles-daemon` and add to default runlevel. DMS integrates with it automatically. See `scripts/toggle-profile.sh` for F12 toggle with notification.

Polkit rule required for non-root profile switching — see `etc/polkit-1/rules.d/10-power-profiles.rules`.

---

## Brightness Keys

`brightnessctl` needs write permission to the backlight device. Add the udev rule from `etc/udev/rules.d/90-backlight.rules` and add your user to the `video` group:
```bash
usermod -aG video <user>
sudo udevadm trigger --subsystem-match=backlight
```

Bind F4/F5 in niri config — see `home/.config/niri/config.kdl`.

---

## Disk Space

50GB root is tight. Gentoo accumulates build artifacts fast. Clean regularly:
```bash
eclean-dist --deep
eclean-pkg --deep
rm -rf /var/tmp/portage/*
```

Old kernel sources in `/usr/src/` are the biggest culprit — remove anything you're not actively using.