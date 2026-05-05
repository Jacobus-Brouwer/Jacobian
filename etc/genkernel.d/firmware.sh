#!/bin/bash
INITRAMFS=/boot/initramfs-7.0.0-gentoo-x86_64.img
cd /tmp
rm -rf initrd_work
mkdir initrd_work
cd initrd_work

xzcat "$INITRAMFS" | cpio -idm

mkdir -p lib/firmware
cp /lib/firmware/iwlwifi* lib/firmware/ 2>/dev/null || true
mkdir -p lib/firmware/i915
cp /lib/firmware/i915/adlp_dmc*.bin lib/firmware/i915/ 2>/dev/null || true
cp /lib/firmware/i2c* lib/firmware/ 2>/dev/null || true
mkdir -p lib/firmware/intel/sof
cp /lib/firmware/intel/sof/sof-rpl.ri lib/firmware/intel/sof/ 2>/dev/null || true
mkdir -p lib/firmware/intel/sof-tplg
cp /lib/firmware/intel/sof-tplg/sof-hda-generic-2ch.tplg lib/firmware/intel/sof-tplg/ 2>/dev/null || true

find . | cpio -o -H newc | xz -C crc32 > "$INITRAMFS" 

cd /
rm -rf /tmp/initrd_work
echo "Firmware injected into $INITRAMFS"
