# gentoo-niri-dotfiles

A Wayland-only Gentoo Linux setup running niri as compositor with DankMaterialShell (DMS) via Quickshell as the desktop shell. This combination is unusual enough that documentation is basically nonexistent — I spent 3.5 full days working through problems that had no documented solutions. This repo exists so the next person doesn't have to.

If you're here because you're trying to run niri on Gentoo, or DMS on anything that isn't Arch or NixOS, this should save you a significant amount of time.

---

## System Specs

| Component | Details |
|-----------|---------|
| Machine | ASUS Vivobook K5504VN |
| CPU | Intel i7-13700H (Raptorlake) |
| GPU | Intel Iris Xe (integrated only — no discrete GPU despite the VN suffix) |
| RAM | 16GB |
| Storage | 1TB NVMe |
| Kernel | Linux 7.0.0-gentoo (custom, genkernel) |
| Init | OpenRC |
| Compositor | niri 25.11 |
| Desktop Shell | DankMaterialShell (DMS) via Quickshell |
| Terminal | Alacritty |
| Audio | PipeWire + SOF firmware |
| Display Server | Wayland only — no X11 at all |

---
## Screenshots

![Desktop](ScreenShots/Desktop.png)
![Terminal](ScreenShots/Terminal.png)
![Spotify - Jacobian Theme](ScreenShots/Spotify.png)

---
## Critical Kernel Parameters

These **must** be present in your GRUB config. Without them the system will hard freeze — no warning, no recovery, just a complete lockup requiring a hard power off.

```
i915.enable_guc=0 i915.enable_dc=0 i915.nuclear_pageflip=0
```

Add them to `/etc/default/grub`:

```
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash i915.enable_guc=0 i915.enable_dc=0 i915.nuclear_pageflip=0"
```

Then regenerate:
```bash
grub-mkconfig -o /boot/grub/grub.cfg
```

**Always verify these are present after any grub-mkconfig run.** They are easy to lose during kernel upgrades if you forget to check.

These parameters disable GPU Microcontroller (GuC), Display C-states (DC), and nuclear pageflip respectively. The defaults are correct for most hardware — this is a specific quirk of the Raptorlake iGPU on this ASUS model, likely a BIOS firmware issue.

---

## make.conf

```
COMMON_FLAGS="-march=raptorlake -O2 -pipe"
CFLAGS="${COMMON_FLAGS}"
CXXFLAGS="${COMMON_FLAGS}"
FCFLAGS="${COMMON_FLAGS}"
FFLAGS="${COMMON_FLAGS}"
MAKEOPTS="-j16"
USE="wayland -X pipewire dbus screencast -cups -dvd -dvdr -cdda -cdr -gpm -test-rust"
VIDEO_CARDS="intel"
INPUT_DEVICES="libinput"
ACCEPT_KEYWORDS="~amd64"
ACCEPT_LICENSE="*"
FEATURES="-verify-sig -gpg-keepalive -getbinpkg binpkg-ignore-signature"
LC_MESSAGES=C.UTF-8
```

Key points:
- `wayland -X` — Wayland only, no X11. This aggressively removes X11 dependencies system-wide.
- `-march=raptorlake` — CPU-specific optimisations for i7-13700H
- `VIDEO_CARDS="intel"` — Intel integrated only, no nvidia/amdgpu

---

## Kernel Configuration

Built with genkernel. Critical options beyond the standard desktop config:

```
CONFIG_BLK_DEV_NVME=y        # Must be built-in, NOT =m. Modular causes boot failure.
CONFIG_DRM_I915=y             # Must be built-in for early KMS and Plymouth
CONFIG_DRM=y                  # Must be built-in — i915 depends on this
```

`CONFIG_BLK_DEV_NVME=m` is a silent killer — the kernel boots, finds no root partition, and panics. Easy to miss during `make oldconfig` on a major version upgrade.

`CONFIG_DRM_I915` dependency chain: if `CONFIG_DRM=m`, then `CONFIG_DRM_I915` cannot be `=y`. `make oldconfig` will silently revert it. Set both to `=y` together with:

```bash
scripts/config --set-val CONFIG_DRM y
scripts/config --set-val CONFIG_DRM_I915 y
make oldconfig
```

### Kernel 7.0 Upgrade Notes

Kernel 7.0 removes `CONFIG_PREEMPT_NONE` and `CONFIG_PREEMPT_VOLUNTARY` on x86_64. `make oldconfig` will auto-select `CONFIG_PREEMPT` (full preemption) without asking. Switch to `PREEMPT_LAZY` instead for better desktop latency:

```
General Setup → Preemption Model → Scheduler-controlled preemption (PREEMPT_LAZY)
```

Note: Preemption is under **General Setup**, not Processor type. Easy to miss.

---

## Initramfs

Built with genkernel. The firmware injection is a two-step process because `--no-firmware` is required to avoid packaging conflicts, with a custom script injecting firmware afterwards.

### Build command

```bash
genkernel --all-ramdisk-modules --no-firmware --plymouth --plymouth-theme=galaxy initramfs
```

### Firmware injection

See `etc/genkernel.d/firmware.sh`. This injects:
- iwlwifi firmware (WiFi)
- i2c firmware
- SOF firmware (audio: `sof-rpl.ri`, `sof-hda-generic-2ch.tplg`)
- i915 DMC firmware (`adlp_dmc.bin` and variants) — without this, i915 fails to load DMC and display power management is broken

Run after every genkernel build:
```bash
/etc/genkernel.d/firmware.sh
```

### genkernel naming quirk

genkernel outputs `initramfs-<version>-gentoo.img` (without `x86_64`) but GRUB looks for `initramfs-<version>-gentoo-x86_64.img`. You need to copy:

```bash
cp /boot/initramfs-7.0.0-gentoo.img /boot/initramfs-7.0.0-gentoo-x86_64.img
```

Do this before running the firmware script so the script targets the right file.

---

## DMS (DankMaterialShell) on Gentoo

DMS is not officially supported on Gentoo. These are the fixes required to make it work.

### Quickshell I3 imports

DMS ships QML files that import `Quickshell.I3` — an X11/i3 IPC module. On a Wayland-only system with no X11, this causes Quickshell to crash on launch with no useful error message.

Fix: comment out all `Quickshell.I3` imports in the DMS QML files:

```bash
grep -r "Quickshell.I3" /usr/local/share/quickshell/dms/
```

Comment out every line that imports `Quickshell.I3`. The DMS UI will still work — the I3 integration is only relevant for i3/sway users.

### Building Quickshell from source

The Quickshell package in Portage may lag behind DMS requirements. Build from source:

```bash
cd /quickshell  # or wherever you clone it
git pull
rm -rf build
export PATH=$PATH:/usr/lib64/qt6/libexec  # required for qmlimportscanner
cmake -Bbuild -GNinja -DX11=OFF -DVENDOR_CPPTRACE=ON
ninja -C build
sudo ninja -C build install
```

`X11=OFF` is required on a Wayland-only system. `VENDOR_CPPTRACE=ON` avoids a dependency issue.

After any Qt6 upgrade, Quickshell must be rebuilt — the compiled binary links against specific Qt6 symbols that change between versions. The error looks like:

```
qs: symbol lookup error: libQt6Qml.so.6: undefined symbol: _ZN14QObjectPrivateC2E16QtPrivate_6_10_2
```

If you see this, just rebuild Quickshell.

### Qt6 upgrades

Qt6 packages must be emerged together to avoid slot conflicts. Do not emerge them individually:

```bash
emerge -av --jobs=2 --load-average=4 dev-qt/qtbase dev-qt/qtdeclarative dev-qt/qttools dev-qt/qttranslations dev-qt/qtshadertools dev-qt/qtsvg
```

`--jobs=2 --load-average=4` is necessary — parallel Qt6 compilation on 16GB RAM will OOM.

---

## Plymouth

Plymouth works partially. The initramfs starts and stops it correctly but the animation does not display. This is an ongoing issue.

### Known bug: plymouthd path in genkernel

genkernel's initramfs init script (`/init`) checks for `/usr/sbin/plymouthd` but Gentoo installs plymouthd at `/usr/bin/plymouthd`. The condition fails silently and Plymouth never starts.

Fix: after building the initramfs, extract it, patch the path, and repack:

```bash
cd /tmp
mkdir initrd_work && cd initrd_work
xzcat /boot/initramfs-7.0.0-gentoo-x86_64.img | cpio -idm 2>/dev/null
sed -i 's|/usr/sbin/plymouthd|/usr/bin/plymouthd|g' init
find . | cpio -o -H newc | xz -C crc32 > /boot/initramfs-7.0.0-gentoo-x86_64.img
```

Then re-run the firmware injection script.

This is a genkernel bug that should be reported upstream.

### Missing dynamic linker

The initramfs may be missing `/lib/ld-linux-x86-64.so.2`. If plymouthd reports "not found" even with the correct path, copy it in:

```bash
cp /lib64/ld-linux-x86-64.so.2 /tmp/initrd_work/lib/ld-linux-x86-64.so.2
```

### Plymouth quit on OpenRC

Plymouth has no OpenRC init script on Gentoo. Create `/etc/local.d/plymouth-quit.start`:

```bash
#!/bin/bash
plymouth quit
```

```bash
chmod +x /etc/local.d/plymouth-quit.start
```

Without this, plymouthd keeps running after boot and blocks tty1.

---

## Audio (SOF)

The ASUS K5504VN uses Intel SOF firmware for audio. Add to `/etc/modules-load.d/audio.conf`:

```
snd_sof_pci_intel_tgl
```

SOF firmware must be injected into the initramfs — see the firmware injection script. Required files:
- `intel/sof/sof-rpl.ri`
- `intel/sof-tplg/sof-hda-generic-2ch.tplg`

---

## Power Management

### Power profiles

Install `sys-power/power-profiles-daemon` and enable it:

```bash
rc-update add power-profiles-daemon default
rc-service power-profiles-daemon start
```

Three profiles available: `power-saver`, `balanced`, `performance`. DMS integrates with this automatically once the daemon is running.

### F12 profile toggle with notification

See `scripts/toggle-profile.sh`. Bind it in niri config:

```kdl
F12 { spawn "bash" "/home/jacobus/scripts/toggle-profile.sh"; }
```

Requires a polkit rule to allow non-root profile switching — see `etc/polkit-1/rules.d/10-power-profiles.rules`.

### Brightness keys

Bind F4/F5 in niri config:

```kdl
F4 { spawn "brightnessctl" "set" "5%-"; }
F5 { spawn "brightnessctl" "set" "5%+"; }
```

Requires udev rule for non-root backlight access — see `etc/udev/rules.d/90-backlight.rules`.

---

## OpenRC Boot Optimisation

Enable parallel service startup in `/etc/rc.conf`:

```
rc_parallel="YES"
```

Services that can be removed from boot runlevel without consequence on this hardware:
- `bluetooth` (if not used)
- `netmount` (if no NFS/Samba mounts)
- `binfmt` (if not running Wine or Java)
- `chronyd` → move to default runlevel

---

## niri Configuration

Key settings in `~/.config/niri/config.kdl`:

```kdl
input {
    keyboard {
        xkb {
            layout "gb"
        }
    }
    touchpad {
        tap
        natural-scroll
    }
}

output "eDP-1" {
    mode "1920x1080@60.000"
}

window-rule {
    opacity 0.6  // inactive windows
}

prefer-no-csd
```

---

## Session Launch

niri is launched from `~/.zprofile` via `dbus-run-session`. `XDG_RUNTIME_DIR` must be set manually — elogind doesn't create it when using `su -`:

```bash
export XDG_RUNTIME_DIR=/run/user/1000
export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"

if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    exec dbus-run-session niri --session
fi
```

---

## Known Issues

| Issue | Status | Notes |
|-------|--------|-------|
| Plymouth animation not displaying | Unresolved | plymouthd starts and quits correctly, animation never renders |
| `notification-da` segfault on boot | Unresolved | Cosmetic — doesn't affect functionality |
| Down arrow key | Hardware | Physical key failure — not a software issue |
| Qt6 slot conflicts during `@world` | Workaround | Emerge full Qt6 stack together |
| Module mismatch after kernel rebuild | Workaround | Always run `make modules_install` after any bzImage rebuild |

---

## Useful Commands

```bash
# Full kernel rebuild pipeline
cd /usr/src/linux-7.0.0-gentoo
make -j16 bzImage modules
make modules_install
cp arch/x86/boot/bzImage /boot/vmlinuz-7.0.0-gentoo-x86_64
genkernel --all-ramdisk-modules --no-firmware --plymouth --plymouth-theme=galaxy initramfs
cp /boot/initramfs-7.0.0-gentoo.img /boot/initramfs-7.0.0-gentoo-x86_64.img
# patch plymouthd path (see Plymouth section)
/etc/genkernel.d/firmware.sh
grub-mkconfig -o /boot/grub/grub.cfg
# verify i915 params are present before rebooting
grep "i915" /boot/grub/grub.cfg | head -1

# Check initramfs contents
xzcat /boot/initramfs-7.0.0-gentoo-x86_64.img | cpio -t 2>/dev/null | grep -E "iwlwifi.*ucode|adlp_dmc|galaxy|plymouthd"

# Rebuild Quickshell after Qt6 upgrade
cd /quickshell
git pull && rm -rf build
export PATH=$PATH:/usr/lib64/qt6/libexec
cmake -Bbuild -GNinja -DX11=OFF -DVENDOR_CPPTRACE=ON
ninja -C build && sudo ninja -C build install
```

---

## Why Gentoo

The entire point is a system with no bloat and no compromises. `USE="wayland -X"` removes X11 dependencies system-wide — you get a genuinely Wayland-native system, not just Wayland running on top of X11 infrastructure. Everything is compiled for the specific CPU with `-march=raptorlake`. The result is a fast, minimal, fully understood system where nothing is running that you didn't explicitly choose to run.

It took a long time to get here. It was worth it.