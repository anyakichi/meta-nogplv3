# packagegroup-base-vfat recommends dosfstools (mkfs.vfat / fsck.vfat), which is
# GPL-3.0-only in kirkstone.  It is pulled in whenever MACHINE_FEATURES has
# "vfat" -- qemux86-64 does, through the generic x86 machine include.
#
# RRECOMMENDS is soft only at do_rootfs; bitbake still has to resolve it while
# building, so a skipped provider is as fatal here as an RDEPENDS.
#
# mkfs.vfat and mkdosfs come from busybox (GPL-2.0-only) instead, see
# recipes-core/busybox/busybox_%.bbappend.  fsck.vfat has no replacement, so a
# FAT filesystem cannot be checked on the target.
RRECOMMENDS:packagegroup-base-vfat:remove = "${@oe.utils.conditional('NOGPLV3', 'yes', 'dosfstools', '', d)}"
