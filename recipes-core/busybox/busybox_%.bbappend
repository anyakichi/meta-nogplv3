FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

# dosfstools is GPL-3.0-only and packagegroup-base-vfat loses it (see
# recipes-core/packagegroups/packagegroup-base.bbappend).  busybox is
# GPL-2.0-only and carries the same mkfs in util-linux/mkfs_vfat.c, off in
# poky's defconfig, so enable it and keep the ability to create FAT.
#
# mkfs.vfat and mkdosfs only.  busybox has no FAT checker -- util-linux/ has
# fsck_minix.c and a generic fsck(8) wrapper that execs fsck.<fstype> -- so
# checking a FAT filesystem on the target needs a GPL-3.0 dosfstools.
#
# The applets are registered with update-alternatives automatically: the recipe
# derives ALTERNATIVE from the generated busybox.links.
SRC_URI += "${@oe.utils.conditional('NOGPLV3', 'yes', 'file://vfat.cfg', '', d)}"
