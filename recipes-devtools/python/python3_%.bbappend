# python3's default PACKAGECONFIG has gdbm (GPL-3.0-only) in it, and readline
# (GPL-3.0-or-later) up to kirkstone.  Neither stays a build-time dependency:
# the modules built against them are packaged, the shlib scanner turns the
# linkage into RDEPENDS, and readline.so is in python3-core -- the package every
# image with python3 installs.  So this is not about a module nobody uses; it is
# what keeps python3 installable at all.
#
# Drop gdbm: the dbm/gdbm modules are then simply not built (the recipe already
# handles that, see the _gdbm/_dbm entry in its module list), and nothing in
# oe-core needs them.  python3-modules RDEPENDS on python3-gdbm when the option
# is on, so this reaches any image that installs the full python3.
#
# Swap readline for editline: PACKAGECONFIG[editline] builds the same
# interactive-prompt support against libedit, which is BSD-3-Clause.  The two
# are declared as conflicting, so the swap has to be a single operation, which
# is why the append is conditional too.  From scarthgap on, editline is already
# the default and the append is a no-op.
NOGPLV3_PYTHON3_PACKAGECONFIG = "${@oe.utils.conditional('NOGPLV3', 'yes', 'editline', '', d)}"

PACKAGECONFIG:append:class-target = " ${NOGPLV3_PYTHON3_PACKAGECONFIG}"
PACKAGECONFIG:append:class-native = " ${NOGPLV3_PYTHON3_PACKAGECONFIG}"
PACKAGECONFIG:append:class-nativesdk = " ${NOGPLV3_PYTHON3_PACKAGECONFIG}"
PACKAGECONFIG:remove = "${@oe.utils.conditional('NOGPLV3', 'yes', 'gdbm readline', '', d)}"

# python3-tests keeps its RDEPENDS on bash.  It ships CPython's own test suite,
# which shells out to bash, and nothing pulls the package in -- an image that
# asks for it is asking for the test suite, bash included, and do_rootfs will
# say so.
