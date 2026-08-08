# bash-completion is GPL-2.0-only itself, but it RDEPENDS on bash.  It is not
# optional in the way it looks: bash-completion.bbclass adds a build-time
# DEPENDS on it for every recipe that inherits the class, and util-linux is one
# of those, so this dependency reaches packagegroup-core-boot.
#
# The completion scripts are useless without bash, but the package is installed
# into no image; only the unresolvable RDEPENDS is a problem.
RDEPENDS:${PN}:remove = "${@oe.utils.conditional('NOGPLV3', 'yes', 'bash', '', d)}"
