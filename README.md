# meta-nogplv3

Builds poky with the GPLv3 licence family excluded. Supports kirkstone and
scarthgap from the same branch.

Setting `INCOMPATIBLE_LICENSE` alone does not give you a working build. This
layer sets the policy and carries the metadata changes that keep oe-core and
meta-openembedded building under it.

## Usage

Add the layer to the build. Nothing goes in `local.conf`.

```
$ bitbake-layers add-layer /path/to/meta-nogplv3
```

Editing `BBLAYERS` in `conf/bblayers.conf` by hand does the same thing, but
`add-layer` checks `LAYERDEPENDS` and `LAYERSERIES_COMPAT` while it writes, so a
layer added to the wrong release is caught there rather than at the next parse.

Position in `BBLAYERS` does not matter. Which bbappend wins is decided by
`BBFILE_PRIORITY`, which this layer sets to 20, above the poky layers.

The layer works with or without meta-openembedded. Entries that apply to
recipes outside oe-core are keyed by recipe name and are simply inactive when
the layer providing that recipe is absent.

### Supported releases

`LAYERSERIES_COMPAT_nogplv3` is `kirkstone scarthgap`. One branch covers both:
the tables are keyed by recipe name, and a recipe or package a release does not
have costs nothing.

The two places where a package exists under one release only are marked in
`conf/layer.conf` with `bb.utils.contains('LAYERSERIES_CORENAMES', ...)`.
`LAYERSERIES_CORENAMES` is oe-core's own release name, so it says which release
this is without asking the distro.

### Configuration

| Variable | Default | Effect |
| --- | --- | --- |
| `NOGPLV3` | `yes` | Master switch. `no` disables the layer entirely; the build then behaves like plain poky. |
| `NOGPLV3_LICENSES` | GPL-3.0, LGPL-3.0, AGPL-3.0 (`-only` and `-or-later`) | The licences to exclude. |
| `INCOMPATIBLE_LICENSE` | `${NOGPLV3_LICENSES}` | Set by the layer. An explicit value in `local.conf` overrides it. |

`INCOMPATIBLE_LICENSE` is set by the layer rather than left to `local.conf`
because the two belong together: everything here is written for a build with
these licences excluded, and the reverse combination — the layer present but the
variable unset — is the dangerous one. Every adjustment would go inert, the
build would succeed, and the image would quietly ship GPLv3.

To stop excluding licences, set `NOGPLV3 = "no"`, not
`INCOMPATIBLE_LICENSE = ""`. The latter leaves the rest of the layer active.

## The problem this layer solves

`INCOMPATIBLE_LICENSE` is enforced by `base.bbclass` at parse time, per recipe.
A recipe whose packages are all incompatible is `SkipRecipe`d, so it is never
built — and every recipe that `DEPENDS` or `RDEPENDS` on it is dropped with it,
recursively.

Because the unit is the recipe, a single dependency of a package that no image
ever installs takes down everything above it. In `core-image-minimal`:

```
core-image-minimal
  -> packagegroup-core-boot
    -> update-alternatives-opkg      (from the opkg-utils recipe)
      -> bash                        (GPL-3.0-or-later, installed by nothing)
```

The same shape accounts for most of the breakage across oe-core and
meta-openembedded. The recipe's own licence is fine; a bundled shell script, a
test suite or a default-on `PACKAGECONFIG` option reaches for a GNU tool that is
GPLv3.

Only target recipes are affected. `base.bbclass` exempts `-native`,
`-cross-*`, `-crosssdk-*` and `nativesdk-*`, so host tools keep their `make`,
`readline` and `gdbm`. This layer follows the same rule.

## What the layer does

Everything below is conditional on `NOGPLV3` and applies to the target build
only.

### ptest is removed from `DISTRO_FEATURES`

poky puts `ptest` in `POKY_DEFAULT_DISTRO_FEATURES`, so every recipe with a test
suite packages a `<recipe>-ptest`. Dozens of those in oe-core `RDEPEND` on
the GNU tools their suites are written against — `make`, `bash`, `coreutils`,
`sed`, `grep`, `gawk`, `findutils` — and take zlib, util-linux, openssl, expat,
libxml2 and e2fsprogs down with them.

Those suites could not run on a target without those tools anyway, so the
distro feature is dropped rather than the individual dependencies patched.

### Auxiliary packages are dropped

`NOGPLV3_DROP_PACKAGES` in `conf/layer.conf` lists `<recipe>:<package>` pairs
handled by `classes/nogplv3-drop.bbclass`. For each entry the GPLv3 tools are
removed from `RDEPENDS:<package>` and the files `FILES:<package>` claims are
deleted at the end of `do_install`. Emptied of its files, the package is no
longer emitted.

Both halves are required: removing the `RDEPENDS` alone leaves
`do_package_qa`'s `file-rdeps` test to re-derive the same dependency from the
script's shebang.

Since the package is not emitted, the recipe's other packages give up their
dependencies on it too — `lmsensors` recommends `lmsensors-fancontrol`,
`alsa-utils` requires `alsa-utils-scripts`. Left in place those would be
requests for a package that does not exist, and `do_rootfs` would fail on them.

The file list comes from the recipe's own `FILES`, so an upstream change that
renames or moves the files is followed automatically.

A table rather than one bbappend per recipe, because an unmatched `.bbappend` is
a hard error. bbappends can only cover layers that are guaranteed to be present;
a table keyed by recipe name covers any layer.

### How entries are matched

All four tables are keyed by `BPN` — the recipe name with `MLPREFIX` and the
`-native`/`-cross`/`-crosssdk` suffixes stripped — and nothing else.

* **The layer a recipe comes from is not part of the key.** That is what lets
  one table cover oe-core, meta-openembedded and your own layers alike. It also
  means an entry applies to any recipe of that name, including one a BSP layer
  substitutes for the oe-core version. Check that such a recipe splits its
  packages the same way before relying on it.
* **Multilib variants are covered.** `lib32-hdparm` matches the `hdparm` entry,
  and the package name gets `MLPREFIX` back, so `lib32-wiper` is what is
  dropped. `multilib.bbclass` rewrites runtime dependencies the same way, so
  the names removed from `RDEPENDS` are prefixed too — `lib32-opkg-utils`
  depends on `lib32-bash`, not on `bash`.
* **Suffixed variants are not.** `-native`, `-cross*` and `nativesdk-` return
  early, matching oe-core's own licence check, so host tools keep their
  `readline` and `gdbm`.

An entry naming a package the recipe does not have produces a warning at parse
time rather than doing nothing quietly, so an upstream rename is visible:

```
WARNING: nogplv3: e2fsprogs: FILES:e2fsprogs-nosuchpkg is empty, so the
NOGPLV3_DROP_PACKAGES entry for it has no effect -- the package was probably
renamed upstream
```

This is why `NOGPLV3_DROP_PACKAGES` is the one table with release-conditional
entries: a package that exists under one supported release only would otherwise
warn on every parse of the other. The `PACKAGECONFIG` tables have no such check,
so an option a release does not have is simply not found.

A recipe that is GPLv3 in its own right is skipped before any of this and never
reaches the warning, so it does not belong in the tables at all — `samba` is
`GPL-3.0-or-later`, whatever its `ctdb-tests` package depends on.

A malformed entry — wrong number of colon-separated fields — is a parse error.

### Bash scripts are removed from mixed packages

Some recipes put real programs and bundled bash scripts in the same package, so
there is no auxiliary package to drop. `NOGPLV3_DROP_BASH_SCRIPTS` lists those
recipes; every script the recipe installs with a bash shebang is deleted, found
by shebang rather than by path, and the tools come out of `RDEPENDS`.

| Recipe | Removed | Kept |
| --- | --- | --- |
| `opkg-utils` | `opkg-build`, `opkg-feed` — host-side tools, used through `opkg-utils-native` | `update-alternatives` (`#!/bin/sh`), the Python tools |
| `sg3-utils` | `rescan-scsi-bus.sh`, the `scsi_*` helpers | the `sg_*` binaries |
| `rpm` | the rpmbuild helpers (`find-debuginfo.sh`, `find-lang.sh`, `brp-*`, `check-*`) | `rpm`, `rpmbuild`, `librpm`, `librpmbuild`, `python3-rpm` |
| `cockpit` | `cockpit-desktop`, the certificate helper | the web service, the bridge, the UI packages |
| `lvm2` | `lvmconf`, `lvmdump`, `fsadm`, `blkdeactivate` | `lvm`, `dmsetup`, `libdevmapper`, the udev rules |
| `wireguard-tools` | `wg-quick` and its bash completion | `wg` |

`lvm2` and `wireguard-tools` are here rather than in `NOGPLV3_DROP_PACKAGES`
because the scripts moved between releases: kirkstone keeps them in
`lvm2-scripts` and `wireguard-tools-wg-quick`, scarthgap puts some of them in
the main package. Going by shebang rather than by package name covers both
without a release-conditional entry.

### `PACKAGECONFIG` options are dropped or swapped

A default-on `PACKAGECONFIG` option whose build-time `DEPENDS` is a GPLv3 recipe
makes the recipe unbuildable outright. `NOGPLV3_DROP_PACKAGECONFIG` lists
`<recipe>:<option>` pairs to remove.

Where the recipe can build the same feature against something that is not GPLv3,
`NOGPLV3_SWAP_PACKAGECONFIG` lists `<recipe>:<option>:<replacement>` instead, so
the feature survives:

| Recipe | Replacement | Kept |
| --- | --- | --- |
| `bind` | `--with-readline=libedit` | line editing and history in `nsupdate`, `nslookup` |
| `networkmanager` | `-Dreadline=libedit` | interactive `nmcli` |
| `python3` | `--with-readline=editline` | line editing in the interactive prompt |
| `python3-jsonschema` | `nongpl` — oe-core's own name for `format` with `python3-rfc3987` and `python3-strict-rfc3339` swapped out | `format` checking |

This is per recipe and driven by what the recipe supports. libedit is
not a general substitute in oe-core: it installs `editline/readline.h` rather
than `readline/readline.h`, ships no `libreadline.so`, does not `PROVIDE`
readline, and its readline emulation covers a subset of the API. Recipes that
only call `readline()` and `add_history()` would work against it; those using
completion or key binding would not.

`PACKAGECONFIG` is edited through lazily expanded variable operations
(`:remove`, `:append`) rather than from an anonymous python function.
`base.bbclass` expands `PACKAGECONFIG` into `DEPENDS` and
`PACKAGECONFIG_CONFARGS` in its own anonymous function, which runs first.

### Individual bbappends

| Recipe | Change |
| --- | --- |
| `recipes-core/busybox` | Enable `CONFIG_MKDOSFS` and `CONFIG_MKFS_VFAT` so FAT filesystems can still be created without dosfstools |
| `recipes-core/packagegroups` | Drop `dosfstools` from `RRECOMMENDS:packagegroup-base-vfat` |
| `recipes-devtools/python` | Drop `gdbm`, swap `readline` for `editline`, drop the `bash` dependency of `python3-tests` |
| `recipes-support/bash-completion` | Drop the `bash` dependency; `bash-completion.bbclass` gives every recipe that inherits it a build-time `DEPENDS` on this recipe, util-linux included |

## What is lost

The features given up to keep the recipes building.

| Area | Effect |
| --- | --- |
| ptest | No package test suites |
| FAT | `mkfs.vfat` and `mkdosfs` come from busybox; **`fsck.vfat` has no replacement** — busybox has no FAT checker, and its generic `fsck` wrapper needs an `fsck.vfat` to exec |
| Bluetooth | No `bluetoothctl`; the daemon, profiles and D-Bus API are unaffected |
| Networking | No `connmanctl`, no `iwctl`; `nmcli` is kept via libedit |
| LVM | No `fsadm`, so `lvresize --resizefs` and `lvreduce -r` are unavailable — resizing the volume and the filesystem separately still works. Also no `blkdeactivate`, `lvmconf`, `lvmdump` |
| ext4 | No `e2scrub` / `e2scrub_all` (online checking through LVM snapshots) |
| WireGuard | No `wg-quick`; `wg` and the kernel module are unaffected |
| iptables | No `iptables-apply` (interactive apply-with-rollback); `iptables-restore`, which `iptables.service` uses, is unaffected |
| hdparm | No `wiper.sh` (SSD free-block TRIM) |
| ALSA | From scarthgap on, no `alsaconf` / `alsa-info.sh`; `alsamixer`, `amixer`, `aplay` and the rest are unaffected |
| Cockpit | No `cockpit-desktop`, no certificate helper; the web service and the UI are unaffected |
| Interactive prompts | Recipes in `NOGPLV3_DROP_PACKAGECONFIG` lose line editing and history where readline was dropped |

## Adding entries

Before adding to `NOGPLV3_DROP_PACKAGES`, read the recipe's `FILES` for that
package. The entry is only valid if the package is genuinely auxiliary. It must
not claim:

* a shared library — `rpm-build` ships `librpmbuild.so`, which `python3-rpm`
  links against;
* a catch-all path — `mariadb-leftovers` is `FILES = "/"`;
* the recipe's actual programs — `pahole-extra` claims all of `${bindir}`;
* a `-dev` package's headers.

For a mixed package use `NOGPLV3_DROP_BASH_SCRIPTS` instead. The class refuses a
catch-all `FILES` with `bb.fatal` rather than deleting the image directory, and
warns about an entry that matches no package, but the other cases are yours to
check.

### Adding and removing entries

The tables are ordinary variables, so a recipe from any layer can be covered, or
a built-in entry dropped, from `local.conf` or from your own layer's
`conf/layer.conf`. Use `:append` and `:remove`, never `=` or `?=`, which would
replace the built-in lists.

```
# cover a recipe of your own
NOGPLV3_DROP_PACKAGES:append     = " myrecipe:myrecipe-scripts"
NOGPLV3_DROP_BASH_SCRIPTS:append = " myrecipe"

# take a built-in entry out
NOGPLV3_DROP_PACKAGES:remove     = "e2fsprogs:e2fsprogs-e2scrub"
```

`:remove` matches the whole entry, so it has to be written exactly as it appears
in `conf/layer.conf`. Removing every entry for a recipe leaves that recipe
untouched by the layer, and it goes back to failing if something it ships needs
a GPLv3 tool — that is the point: it hands the recipe back to you to handle in
your own layer.

Four recipes have more than one entry and need one `:remove` each:
`lmsensors`, `ostree`, `plymouth`, `scsirastools`. No recipe currently appears
in more than one table.

A release-conditional entry is written as a plain conditional append, so your
own layer can do the same:

```
NOGPLV3_DROP_PACKAGES:append = " ${@bb.utils.contains('LAYERSERIES_CORENAMES', \
    'scarthgap', 'myrecipe:myrecipe-tests', '', d)}"
```

Do not use `NOGPLV3:pn-<recipe> = "no"` to take a recipe out. `NOGPLV3` also
gates `INCOMPATIBLE_LICENSE`, so a `pn-` override on it exempts the recipe from
the licence policy as well — a GPLv3 recipe would then build and could reach the
image.

## Verifying

The licences of everything installed into an image:

```
$ grep -E "^LICENSE:" tmp/deploy/licenses/<image>-<machine>-*/license.manifest | sort -u
```

`do_rootfs` fails on any incompatible package that reaches the image, so a
successful build is itself the check for image contents.

To find what a configuration change breaks, `bitbake -k -n world` reports every
unresolvable dependency in one pass. The root causes are the ones followed by a
`was skipped: it has incompatible license(s)` line; the rest is cascade.

## Limitations

* Verified with `core-image-minimal` and `core-image-base` on `qemux86-64`:
  built on kirkstone, dependency-resolved (`bitbake -k -n`) on scarthgap.
  Multilib is verified by `lib32-opkg-utils` on kirkstone, not by a whole
  multilib image.
* `core-image-full-cmdline` and `core-image-sato` install the GPLv3 command line
  tools (coreutils, sed, grep, gawk, findutils, tar, gzip, bash) directly. They
  cannot be fixed from a layer; the image definition has to change or busybox
  has to take over.
* `packagegroup-self-hosted`, `packagegroup-core-sdk`,
  `packagegroup-core-buildessential`, `packagegroup-core-full-cmdline*` and
  `packagegroup-sdk-target` exist to install GPLv3 toolchains and are out of
  scope by definition.
* Recipes whose package content is entirely bash — `dracut`, target `libtool`,
  and `alsa-utils-scripts` up to kirkstone — have nothing to drop. They block
  `pulseaudio` via `libsdl2`, and `plymouth` via `dracut`.
* Recipes with an unconditional `DEPENDS` on a GPLv3 recipe are not covered:
  `openipmi` on readline, `man-db` on groff and libpipeline, `quilt` on patch,
  `flex` on m4, `intltool` on gettext.
* `-dev` packages that `RDEPENDS` on a GPLv3 tool are not covered, because
  dropping one would take the headers or the source with it: `apr-dev` and
  `apr-util-dev` on bash and libtool, `etcd-dev` on bash.
* The licence policy itself is not validated. Whether the SPDX identifiers cover
  what you need, and how dual-licensed recipes should be read, is a decision for
  the product.

## License

MIT. See `COPYING.MIT`.
