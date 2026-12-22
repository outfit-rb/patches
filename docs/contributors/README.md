# Contributor documentation

What a contributor to outfit-rb/patches needs that no single place in the code can hold. CONTRIBUTING.md, "Writing things down", says what belongs here.
If you use the patches, [the README](../../README.md) says what they are and links to their user documentation.

- [ADR 001](adr/001.md): Outfit keeps every change it makes to source that isn't its own as a patch file in outfit-rb/patches, applied strictly with git apply.

## Before a push

`bin/setup` installs the tools that `mise.toml` pins. `bin/check` needs more on your computer: git, a C compiler, and one way to make Ruby's source at the commit in `4.1/master.yml`. Ruby's repository holds no `configure`, which some patches change, so `bin/check` makes the source as Ruby makes its snapshots.

- **With docker or podman,** it makes the source in containers, with a script of outfit-rb/build-tools. The first run of `bin/check` for a record fetches Ruby's repository at that commit, an image from Docker Hub, and the bundled gems, and keeps the tarball in `tmp/`, so a later run of the same record makes nothing. A new record makes the next run make a new tarball, and a new commit of outfit-rb/build-tools in `.github/workflows/ci.yml` makes it fetch that commit.
- **With neither,** as on Windows, it has git fetch the commit, checks its files against the SHA-256 in the record, and has autoconf 2.72 make `configure`, in a folder of `tmp/` named by the SHA-256 of the record. On Windows, install autoconf in MSYS2 with `pacman -S autoconf2.72`, and run `bin/check` in MSYS2's shell, where `sh` and `autoreconf` are on the `PATH`.

To check against a tarball you made another way, such as the artifact of a CI run, give it to `bin/check --master-source PATH`.

### Traps

- **Your autoconf makes a `configure` that differs from a snapshot's.** MSYS2's autoconf 2.72 differs from the container's in its help text and in its check for large files, among other lines. A series that applies to the source on your computer can fail on CI's, which is made in a container, and the patches that change `configure` are the ones this can affect.
- **MSYS2's `autoconf` command runs the newest version installed,** which is 2.73 when it is installed. `bin/check` sets `WANT_AUTOCONF=2.72`, which the wrapper reads, because 2.73 made a `configure` that differed from the container's by thousands of lines.
- **`configure` is the only generated file in the folder.** A patch that changes another, such as `parse.c`, doesn't apply to it. Make the source in a container to check such a patch.
