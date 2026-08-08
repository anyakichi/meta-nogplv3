# Removes the GPLv3 dependencies of recipes that are otherwise fine: a bundled
# shell script, a test suite or a default-on PACKAGECONFIG option reaching for a
# GNU tool that is GPLv3.  The licence policy is applied to images
# (classes/nogplv3-image.bbclass), and an image that installs such a recipe
# installs the tool with it and stops the build, so this is what keeps the
# recipe installable.
#
# Inherited globally from conf/layer.conf and driven by the tables there, which
# are keyed by recipe name so that one table covers recipes from any layer.  A
# per-recipe .bbappend cannot: an unmatched .bbappend is a hard error, so
# bbappends are limited to layers guaranteed to be present.
#
# For each "<recipe>:<package>" entry of NOGPLV3_DROP_PACKAGES:
#
#   * the GPLv3 tools are taken out of RDEPENDS:<package>, and
#   * the files FILES:<package> claims are deleted at the end of do_install.
#
# Both are needed.  Removing the RDEPENDS alone leaves do_package_qa's
# file-rdeps test to re-derive the same dependency from the shebang of the
# installed script and fail the build again.  Taking the files from the recipe's
# own FILES rather than from a list copied out of it means an upstream update
# that renames or moves them is followed automatically.
#
# Emptied of its files, the package is no longer emitted, so the recipe's other
# packages give up their dependencies on it as well.

# The GPLv3 tools a bundled script typically reaches for.  Only used to filter
# RDEPENDS and RRECOMMENDS -- the files go by FILES, so this list does not have
# to be complete.
NOGPLV3_TOOLS ?= "bash gawk coreutils sed grep findutils which make diffutils \
                  tar gzip cpio bc patch m4 time rsync mtools dosfstools gnupg \
                  parted wget screen msmtp mc texinfo groff gdb binutils \
                  readline gdbm"

# The tables are keyed by BPN, the recipe name with MLPREFIX and the
# -native/-cross/-crosssdk suffixes stripped, so that a multilib variant
# (lib32-hdparm) is covered by the same entry as the plain recipe.  The suffixed
# variants are excluded separately, by the inherits_class guards below, since
# nothing they build is installed into an image.
def nogplv3_table_fields(d, var, field, arity):
    bpn = d.getVar('BPN')
    out = []
    for entry in (d.getVar(var) or '').split():
        parts = entry.split(':')
        if len(parts) != arity:
            bb.fatal("nogplv3: %s: malformed entry %r, expected %d "
                     "colon-separated fields" % (var, entry, arity))
        if parts[0] == bpn:
            out.append(parts[field])
    return out

# Package names carry MLPREFIX, so a multilib variant drops lib32-wiper where
# the plain recipe drops wiper.
def nogplv3_dropped_packages(d):
    prefix = d.getVar('MLPREFIX') or ''
    return [prefix + pkg
            for pkg in nogplv3_table_fields(d, 'NOGPLV3_DROP_PACKAGES', 1, 2)]

def nogplv3_drops_bash_scripts(d):
    return d.getVar('BPN') in (d.getVar('NOGPLV3_DROP_BASH_SCRIPTS') or '').split()

# A recipe that builds its packages with do_split_packages -- alsa-utils from
# wrynose on -- declares their RDEPENDS in the recipe but has none of them in
# PACKAGES at parse time.  Take the package names from the dependency variables
# themselves, or the tools stay in the packages the split does create.
def nogplv3_declared_packages(d):
    prefix = (d.getVar('MLPREFIX') or '') + (d.getVar('BPN') or '')
    names = set()
    for key in d.keys():
        for var in ('RDEPENDS:', 'RRECOMMENDS:'):
            if not key.startswith(var):
                continue
            pkg = key[len(var):]
            # ":" here is an override on the package's own variable, and a
            # ":remove" on the base name covers it.
            if pkg.startswith(prefix) and ':' not in pkg:
                names.add(pkg)
    return names

# multilib.bbclass rewrites a recipe's runtime dependencies with MLPREFIX, so
# lib32-opkg-utils depends on lib32-bash, not on bash.  The bare names are kept
# as well for the dependencies the class extender leaves alone.
def nogplv3_tools(d):
    prefix = d.getVar('MLPREFIX') or ''
    tools = (d.getVar('NOGPLV3_TOOLS') or '').split()
    if not prefix:
        return tools
    return [prefix + tool for tool in tools] + tools

# A directory left empty by a deletion is not claimed by any package and fails
# do_package's installed-vs-shipped test, so it goes too.  Bounded at ${D}, and
# tolerant of a parent an earlier pass already took: two entries for the same
# recipe can name nested paths, and pcp does.
def nogplv3_prune_empty_parents(dest, path):
    import os

    parent = os.path.dirname(path)
    while parent.startswith(dest + os.sep):
        try:
            if os.listdir(parent):
                break
            os.rmdir(parent)
        except OSError:
            break
        parent = os.path.dirname(parent)

def nogplv3_drop_package_files(d, pkg):
    import glob
    import os
    import shutil

    dest = d.getVar('D')
    for pattern in (d.getVar('FILES:%s' % pkg) or '').split():
        # A catch-all package (mariadb-leftovers is FILES = "/") would take the
        # whole image directory with it.  Fail loudly instead.
        if pattern.strip() in ('/', ''):
            bb.fatal("nogplv3: FILES:%s is %r -- refusing to drop a catch-all "
                     "package, remove it from NOGPLV3_DROP_PACKAGES" % (pkg, pattern))
        for path in glob.glob(dest + pattern):
            # An earlier pattern may already have taken it with its directory.
            if not os.path.lexists(path):
                continue
            if os.path.isdir(path) and not os.path.islink(path):
                shutil.rmtree(path)
            else:
                os.remove(path)

            nogplv3_prune_empty_parents(dest, path)

# Recipes whose main package mixes real binaries with bundled bash scripts, so
# that dropping a whole package is not an option.  The scripts are found by
# their shebang rather than by a hardcoded list of paths, so a poky or meta-oe
# update that adds or renames one is followed automatically.
def nogplv3_drop_bash_scripts(d):
    import os
    import re

    shebang = re.compile(rb'^#!\s*(/usr)?/bin/(env\s+)?bash\b')
    dest = d.getVar('D')
    for dirpath, _, files in os.walk(dest):
        for fn in files:
            path = os.path.join(dirpath, fn)
            if os.path.islink(path) or not os.path.isfile(path):
                continue
            try:
                with open(path, 'rb') as fh:
                    first = fh.readline()
            except OSError:
                continue
            if shebang.match(first):
                os.remove(path)
                nogplv3_prune_empty_parents(dest, path)

def nogplv3_dropped_packageconfig(d):
    return nogplv3_table_fields(d, 'NOGPLV3_DROP_PACKAGECONFIG', 1, 2)

# "<recipe>:<option>:<replacement>" -- where upstream offers a non-GPLv3 backend
# the option is swapped rather than dropped, so the feature survives.
def nogplv3_swapped_packageconfig(d, field):
    return nogplv3_table_fields(d, 'NOGPLV3_SWAP_PACKAGECONFIG', field, 3)

def nogplv3_packageconfig_active(d):
    if d.getVar('NOGPLV3') != 'yes':
        return False
    for c in ('native', 'nativesdk', 'cross', 'crosssdk'):
        if bb.data.inherits_class(c, d):
            return False
    return True

def nogplv3_packageconfig_removals(d):
    if not nogplv3_packageconfig_active(d):
        return ''
    return ' '.join(nogplv3_dropped_packageconfig(d) +
                    nogplv3_swapped_packageconfig(d, 1))

def nogplv3_packageconfig_additions(d):
    if not nogplv3_packageconfig_active(d):
        return ''
    return ' '.join(nogplv3_swapped_packageconfig(d, 2))

# PACKAGECONFIG is edited through variable operations rather than from the
# anonymous python function below: base.bbclass expands PACKAGECONFIG into
# DEPENDS and PACKAGECONFIG_CONFARGS in its own anonymous function, which runs
# first, so by then DEPENDS is already set.  ":remove" and ":append" are applied
# lazily at expansion and so are in effect when base.bbclass reads the variable.
#
# Appends are applied before removes at expansion, so a swap is one operation.
PACKAGECONFIG:append = " ${@nogplv3_packageconfig_additions(d)}"
PACKAGECONFIG:remove = "${@nogplv3_packageconfig_removals(d)}"

python nogplv3_do_drop() {
    for pkg in nogplv3_dropped_packages(d):
        nogplv3_drop_package_files(d, pkg)

    if nogplv3_drops_bash_scripts(d):
        nogplv3_drop_bash_scripts(d)
}

python () {
    if d.getVar('NOGPLV3') != 'yes':
        return

    # Nothing these build is installed into an image, so leave them alone.
    if bb.data.inherits_class('native', d) or bb.data.inherits_class('nativesdk', d):
        return
    if bb.data.inherits_class('cross', d) or bb.data.inherits_class('crosssdk', d):
        return

    tools = nogplv3_tools(d)
    dropped = nogplv3_dropped_packages(d)
    bash_scripts = nogplv3_drops_bash_scripts(d)

    if not dropped and not bash_scripts:
        return

    # An entry whose package upstream has renamed or removed would delete
    # nothing and the dependency it exists to remove would come back, so say so
    # rather than leave it to be rediscovered as an unresolvable dependency.
    for pkg in dropped:
        if not (d.getVar('FILES:%s' % pkg) or '').strip():
            bb.warn("nogplv3: %s: FILES:%s is empty, so the "
                    "NOGPLV3_DROP_PACKAGES entry for it has no effect -- the "
                    "package was probably renamed upstream"
                    % (d.getVar('PN'), pkg))

    packages = (d.getVar('PACKAGES') or '').split()
    removals = {}

    for pkg in dropped:
        removals.setdefault(pkg, set()).update(tools)

    # For a recipe in NOGPLV3_DROP_BASH_SCRIPTS the scripts can be in any of its
    # packages, so every package loses the tools -- consistent, since the files
    # that needed them are gone.
    if bash_scripts:
        for pkg in set(packages) | nogplv3_declared_packages(d):
            removals.setdefault(pkg, set()).update(tools)

    # A dropped package ships nothing and so is not emitted at all.  Anything
    # else in the recipe that depends on it -- lmsensors on lmsensors-fancontrol,
    # alsa-utils on alsa-utils-scripts -- would be asking for a package that
    # does not exist and would fail at do_rootfs, so drop those references too.
    if dropped:
        for pkg in packages:
            removals.setdefault(pkg, set()).update(dropped)

    for pkg, names in removals.items():
        names = ' '.join(sorted(names))
        d.setVar('RDEPENDS:%s:remove' % pkg, names)
        d.setVar('RRECOMMENDS:%s:remove' % pkg, names)

    d.appendVarFlag('do_install', 'postfuncs', ' nogplv3_do_drop')
}
