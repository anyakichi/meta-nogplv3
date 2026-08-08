# bash-completion is GPL-2.0-only itself, but it RDEPENDS on bash.  It is not
# as far from an image as it looks: bash-completion.bbclass gives every recipe
# that inherits it a ${PN}-bash-completion package that RDEPENDS on this one, so
# installing any of those -- util-linux-bash-completion, for instance -- would
# bring bash in with it.
#
# The completion scripts are useless without bash, which is the point: nothing
# that ships them belongs in an image that has no bash.
RDEPENDS:${PN}:remove = "${@oe.utils.conditional('NOGPLV3', 'yes', 'bash', '', d)}"
