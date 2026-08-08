# Applies the license policy to the image rather than to the build.
#
# Inherited by every image recipe through IMAGE_CLASSES (see conf/layer.conf),
# which is what gives INCOMPATIBLE_LICENSE recipe-local scope.  Only the image
# recipe sees it, so no other recipe is license-checked at parse time and
# nothing is skipped for its license.
#
# The check that matters still happens: license_image.bbclass reads
# INCOMPATIBLE_LICENSE while the rootfs manifest is written and calls bb.fatal
# on any package in the image whose license is excluded.  It is a check and not
# a filter -- a GPLv3 package that reaches the image stops the build rather than
# being dropped from it -- so the rest of this layer exists to keep those
# packages out of the image in the first place.
#
# This is what the reference manual recommends: setting INCOMPATIBLE_LICENSE
# globally "does not allow a feasible build (because it becomes impossible to
# satisfy build time dependencies)", since a recipe is skipped for its license
# even where a dependent needs nothing but its headers.

INCOMPATIBLE_LICENSE = "${@bb.utils.contains('NOGPLV3', 'yes', d.getVar('NOGPLV3_LICENSES'), '', d)}"
