# meta-nogplv3

Builds poky with the GPLv3 licence family excluded. Supports kirkstone,
scarthgap and wrynose from the same branch.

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

Added to a build tree that has already built without it, `perl` needs
`bitbake -c cleansstate perl` once. It builds in `${S}` with no
`do_configure[cleandirs]`, so the `GDBM_File.so` from the earlier build survives
the `PACKAGECONFIG` change and `do_package_qa` fails on its `libgdbm`
dependency. Any recipe that builds in-tree can need the same.

The layer works with or without meta-openembedded. Entries that apply to
recipes outside oe-core are keyed by recipe name and are simply inactive when
the layer providing that recipe is absent.

### Supported releases

`LAYERSERIES_COMPAT_nogplv3` is `kirkstone scarthgap wrynose`. One branch covers
all three: the tables are keyed by recipe name, and a recipe or package a
release does not have costs nothing.

Where a package or a `PACKAGECONFIG` option exists under some releases and not
others, the entry is marked in `conf/layer.conf` with
`bb.utils.contains('LAYERSERIES_CORENAMES', ...)`. `LAYERSERIES_CORENAMES` is
oe-core's own release name, so it says which release this is without asking the
distro.

wrynose uses the `bitbake-setup` layout — `openembedded-core` and `meta-yocto`
rather than `poky`, and configuration fragments rather than `local.conf`. None
of that changes how the layer is added or what it does.

### oe-core's own no-gplv3.inc

From scarthgap on, oe-core ships
`meta/conf/distro/include/no-gplv3.inc`. It is not required by any distro; you
`require` it yourself. It documents a minimal set of settings for the same goal
and overlaps with this layer in a few places — `packagegroup-base-vfat` losing
`dosfstools`, `bluez5` losing `readline`, `tar` leaving
`MACHINE_ESSENTIAL_EXTRA_RDEPENDS`.

It is deliberately narrow: "The intent is to allow some images/configurations to
build, not everything." It works by `:pn-` overrides on named recipes in a conf
file. This layer covers more recipes, keys its tables by recipe name so they
reach any layer, and does not need to be `require`d into a distro. Using both is
redundant rather than harmful.

### Configuration

| Variable | Default | Effect |
| --- | --- | --- |
| `NOGPLV3` | `yes` | Master switch. `no` disables the layer entirely; the build then behaves like plain poky. |
| `NOGPLV3_LICENSES` | `GPL-3.0* LGPL-3.0* AGPL-3.0*` | The licences to exclude. |
| `INCOMPATIBLE_LICENSE` | `${NOGPLV3_LICENSES}`, **in image recipes only** | Set by `classes/nogplv3-image.bbclass`, which every image inherits through `IMAGE_CLASSES`. |

The policy is set by the layer rather than left to `local.conf` because the two
belong together: everything here is written for a build with these licences
excluded, and the reverse combination — the layer present but no policy — is the
dangerous one. Every adjustment would go inert, the build would succeed, and the
image would quietly ship GPLv3.

`NOGPLV3_LICENSES` uses the three wildcards oe-core supports. They expand to
`GPL-3.0-only`, `GPL-3.0-or-later` and the `-only`/`-or-later` pair of each of
the other two — nothing else; the expansion is a fixed table in
`expand_wildcard_licenses`, and any other wildcard is a `bb.fatal`. Spelling all
six out means the same thing, and this is the setting the reference manual
documents as the regularly tested one.

To stop excluding licences, set `NOGPLV3 = "no"`, which turns off the policy and
the adjustments together. `NOGPLV3:pn-<image> = "no"` does the same for one
image.

## Where the policy applies

`INCOMPATIBLE_LICENSE` is set in image recipes, not globally. This is what the
[reference manual][ref] recommends, and it is the difference between a feasible
build and an unbuildable one:

> When the variable is set globally, recipes that provide no alternatives to
> listed incompatible licenses are not built. […] Most of the time this does not
> allow a feasible build (because it becomes impossible to satisfy build time
> dependencies), so the recommended way to implement license restrictions is to
> set the variable in specific image recipes where the restrictions must apply.

[ref]: https://docs.yoctoproject.org/dev/ref-manual/variables.html#term-INCOMPATIBLE_LICENSE

Set globally, `base.bbclass` `SkipRecipe`s any recipe whose packages are all
incompatible, and every recipe that `DEPENDS` or `RDEPENDS` on it goes with it,
recursively. The dependency does not have to be a real one: `openipmi` wants
nothing from readline but its header, `flex` wants m4 at build time only, and
both are dropped anyway. Nothing distinguishes them from a genuine runtime
dependency at that level.

Scoped to the image, no recipe is license-checked at parse time and nothing is
skipped. The check that matters still runs: `license_image.bbclass` reads
`INCOMPATIBLE_LICENSE` while the rootfs manifest is written and calls
`bb.fatal` on any package in the image whose licence is excluded.

```
ERROR: core-image-base-1.0-r0 do_rootfs: Some packages cannot be installed
into the image because they have incompatible licenses:
	tar (GPL-3.0-only)
```

(kirkstone and scarthgap report the first offending package and stop; wrynose
collects them all first.)

## The problem this layer solves

That check is a check, not a filter. A GPLv3 package that reaches the image
stops the build; it is not quietly dropped from it. So the licence policy alone
still does not give you a working image, and the rest of this layer exists to
keep those packages out of the rootfs.

The shape is always the same, and in `core-image-base` it is:

```
core-image-base
  -> packagegroup-base-extended
    -> packagegroup-base
      -> packagegroup-base-vfat       (COMBINED_FEATURES has "vfat")
        -> dosfstools                 (GPL-3.0-only, recommended)
```

The recipe's own licence is fine; a bundled shell script, a test suite or a
default-on `PACKAGECONFIG` option pulls in a GNU tool that is GPLv3, and
installing the recipe installs the tool with it.

Only what reaches an image matters. `-native`, `-cross-*`, `-crosssdk-*` and
`nativesdk-*` recipes are never installed into one, so host tools keep their
`make`, `readline` and `gdbm`. This layer's adjustments follow the same rule.

`ptest` stays in `DISTRO_FEATURES`. The `<recipe>-ptest` packages depend on the
GNU tools their suites are written against, but no image installs them unless
you ask for `ptest-pkgs`, and asking for that is asking for those tools.

## What the layer does

Everything below is conditional on `NOGPLV3` and applies to the target build
only.

### GNU tar leaves the essential packages

From wrynose on, `conf/machine/include/qemu.inc` adds `tar` to
`MACHINE_ESSENTIAL_EXTRA_RDEPENDS` — "Use gnu tar so we can handle sparse files
in testimage debug archives" — which puts GPL-3.0-only tar in every image built
for a qemu machine, `core-image-minimal` included. The layer removes it; busybox
provides `tar` and stays. This is a no-op on releases whose `qemu.inc` does not
add it.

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

Those two are also why the table is not limited to helpers that some image
happens to install: several are dragged in by the recipe's own main package, so
the recipe cannot be installed at all until the helper is gone. The rest are
listed for consistency — they call a tool the image does not have, so they would
not work there either.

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
  early. Nothing they build is installed into an image, so host tools keep their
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
| `alsa-utils` | `alsaconf`, `alsa-info.sh`, `alsabat-test.sh` (wrynose) | `alsamixer`, `amixer`, `aplay` and the other binaries |
| `cockpit` | `cockpit-desktop`, the certificate helper | the web service, the bridge, the UI packages |
| `lvm2` | `lvmconf`, `lvmdump`, `fsadm`, `blkdeactivate` | `lvm`, `dmsetup`, `libdevmapper`, the udev rules |
| `wireguard-tools` | `wg-quick` and its bash completion | `wg` |

`lvm2` and `wireguard-tools` are here rather than in `NOGPLV3_DROP_PACKAGES`
because the scripts moved between releases: kirkstone keeps them in
`lvm2-scripts` and `wireguard-tools-wg-quick`, scarthgap puts some of them in
the main package. Going by shebang rather than by package name covers both
without a release-conditional entry.

`alsa-utils` is here for wrynose only, and for a different reason: wrynose
builds most of its packages with `do_split_packages`, so there is no
`FILES:<package>` at parse time for `NOGPLV3_DROP_PACKAGES` to delete from.
Removing the scripts by shebang means the split never creates their packages,
and the empty `alsa-utils` metapackage that requires all of them is assembled
from the packages that were created. Those packages' `RDEPENDS` are declared in
the recipe even though the packages do not exist yet, so the class takes the
names from the dependency variables as well as from `PACKAGES`.

### `PACKAGECONFIG` options are dropped or swapped

A default-on `PACKAGECONFIG` option whose `DEPENDS` is a GPLv3 recipe does not
stay a build-time dependency: what links against `libreadline` gets a runtime
dependency on readline through the shlib scanner, so installing the recipe
installs readline. There is no file to drop — the feature has to be compiled
out. `NOGPLV3_DROP_PACKAGECONFIG` lists `<recipe>:<option>` pairs to remove.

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
| `recipes-devtools/python` | Drop `gdbm`, swap `readline` for `editline` — `readline.so` is in `python3-core`, so this is what keeps python3 installable |
| `recipes-support/bash-completion` | Drop the `bash` dependency; `bash-completion.bbclass` gives every recipe that inherits it a `${PN}-bash-completion` package with `RDEPENDS` on this one, so installing any of those would install bash |

## What is lost

The features given up to keep the recipes installable.

| Area | Effect |
| --- | --- |
| tar | GNU `tar` is not installed; busybox `tar` is. It has no `--sparse`, no `--xattrs` and no `--acls` |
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
untouched by the layer: it still builds, and an image that installs it fails at
`do_rootfs` on whatever GPLv3 package it brings along — that is the point, it
hands the recipe back to you to handle in your own layer.

Four recipes have more than one entry and need one `:remove` each:
`lmsensors`, `ostree`, `plymouth`, `scsirastools`. No recipe currently appears
in more than one table.

A release-conditional entry is written as a plain conditional append, so your
own layer can do the same:

```
NOGPLV3_DROP_PACKAGES:append = " ${@bb.utils.contains('LAYERSERIES_CORENAMES', \
    'scarthgap', 'myrecipe:myrecipe-tests', '', d)}"
```

`NOGPLV3:pn-<recipe> = "no"` takes a recipe out of the adjustments too, and on
an ordinary recipe that is all it does — `NOGPLV3` gates the licence policy only
where the policy is set, which is the image recipes. On an image,
`NOGPLV3:pn-<image> = "no"` therefore lifts the licence check for that image
as well.

## Verifying

The licences of everything installed into an image:

```
$ grep -E "^LICENSE:" tmp/deploy/licenses/<image>-<machine>-*/license.manifest | sort -u
```

`do_rootfs` fails on any incompatible package that reaches the image, so a
successful build is itself the check for image contents.

Grepping for `GPL-3.0` rather than the exact identifiers will match
`GPL-3.0-with-GCC-exception`, which is the licence of `libgcc` and `libstdc++`
and is deliberately not excluded — the GCC Runtime Library Exception is what
allows them to be linked into anything, and no gcc-built system can do without
them. The wildcards do not cover it.

The failure names the package but not the path it came in on. The package
manager's own resolution is in the image's `log.do_rootfs`, under
`tmp/work/<machine>/<image>/`, and `oe-pkgdata-util` answers the rest:

```
$ oe-pkgdata-util lookup-recipe bash        # which recipe produces a package
$ oe-pkgdata-util read-value RDEPENDS bash  # what it drags in
```

## Limitations

* Verified by building `core-image-minimal` and `core-image-base` on
  `qemux86-64`, on kirkstone, scarthgap and wrynose. Multilib is verified by
  `lib32-opkg-utils` on kirkstone, not by a whole multilib image.
* meta-openembedded is covered on all three releases. On wrynose the entries
  were exercised by building the recipes they name — `alsa-utils`, `lvm2`,
  `wireguard-tools`, `hdparm`, `lmsensors`, `sdparm`, `iptables`, `pcp`,
  `netdata`, `man-pages` — rather than by an image that installs them.
* Recipes whose *main* package requires a GPLv3 tool are not covered: there is
  no helper to drop, and taking the tool out of a package that genuinely uses it
  would be a lie. `netdata`, `firewalld`, `snapper`, `bcc`, `openvpn` and
  `xfsprogs` all require bash outright. They build; an image cannot install
  them. `NOGPLV3_DROP_BASH_SCRIPTS` is how to take one on, once you have read
  what its scripts do.
* `core-image-full-cmdline` and `core-image-sato` install the GPLv3 command line
  tools (coreutils, sed, grep, gawk, findutils, tar, gzip, bash) directly. They
  cannot be fixed from a layer; the image definition has to change or busybox
  has to take over.
* `packagegroup-self-hosted`, `packagegroup-core-sdk`,
  `packagegroup-core-buildessential`, `packagegroup-core-full-cmdline*` and
  `packagegroup-sdk-target` exist to install GPLv3 toolchains and are out of
  scope by definition.
* Recipes whose package content is entirely bash — `dracut`, target `libtool`,
  and `alsa-utils-scripts` up to kirkstone — have nothing to drop. They build,
  but an image cannot install them.
* `-dev` packages that `RDEPENDS` on a GPLv3 tool are not covered, because
  dropping one would take the headers or the source with it: `apr-dev` and
  `apr-util-dev` on bash and libtool, `etcd-dev` on bash. An image with
  `dev-pkgs` in `IMAGE_FEATURES` will hit them.
* The licence policy itself is not validated. Whether the SPDX identifiers cover
  what you need, and how dual-licensed recipes should be read, is a decision for
  the product.

## License

MIT. See `COPYING.MIT`.
