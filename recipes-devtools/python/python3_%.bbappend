# python3's default PACKAGECONFIG has gdbm (GPL-3.0-only) in it, and readline
# (GPL-3.0-or-later) up to kirkstone.  These are build-time DEPENDS, so python3
# does not merely lose a module -- the recipe itself becomes unbuildable, and
# with it every recipe that runtime-depends on a python3-* package.  opkg-utils
# is one, which is how this reaches packagegroup-core-boot and therefore every
# image.
#
# Drop gdbm: the dbm/gdbm modules are then simply not built (the recipe already
# handles that, see the _gdbm/_dbm entry in its module list), and nothing in
# oe-core needs them.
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

# python3-tests ships CPython's own test suite, parts of which shell out to
# bash.  Nothing installs python3-tests, but the unresolvable RDEPENDS is fatal
# for the recipe all the same.
RDEPENDS:${PN}-tests:remove = "${@oe.utils.conditional('NOGPLV3', 'yes', '${MLPREFIX}bash', '', d)}"

# With the RDEPENDS gone, do_package_qa's file-rdeps test picks up the same bash
# from the shebang of test/ziptestdata/header.sh.  That file is a fixture the
# zipimport tests build an archive out of, not something the package executes,
# so there is nothing to fix in the package; silence the test for it.
INSANE_SKIP:${PN}-tests += "${@oe.utils.conditional('NOGPLV3', 'yes', 'file-rdeps', '', d)}"
