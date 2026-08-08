# packagegroup-base-vfat recommends dosfstools (mkfs.vfat / fsck.vfat), which is
# GPL-3.0-only.  It is pulled in whenever MACHINE_FEATURES has "vfat" --
# qemux86-64 does, through the generic x86 machine include.
#
# A recommend is soft in that the rootfs is still assembled without it, but it
# is installed when it can be, and dosfstools can be -- so it lands in the image
# and the licence check stops the build.
#
# mkfs.vfat and mkdosfs come from busybox (GPL-2.0-only) instead, see
# recipes-core/busybox/busybox_%.bbappend.  fsck.vfat has no replacement, so a
# FAT filesystem cannot be checked on the target.
RRECOMMENDS:packagegroup-base-vfat:remove = "${@oe.utils.conditional('NOGPLV3', 'yes', 'dosfstools', '', d)}"
