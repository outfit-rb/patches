# Contributor documentation

What a contributor to outfit-rb/patches needs that no single place in the code can hold. CONTRIBUTING.md, "Writing things down", says what belongs here.
The documentation for people who use the patches starts at [the user documentation](../../README.md).

- [ADR 001](adr/001.md): Outfit keeps every change it makes to source that isn't its own as a patch file in outfit-rb/patches, applied strictly with git apply.

## Before a push

`bin/setup` installs the tools that `mise.toml` pins. `bin/check` needs three more on your computer: git, a C compiler, and docker or podman. It makes Ruby's source at the commit in `4.1/master.yml` in containers, with a script of outfit-rb/build-tools, because Ruby's repository holds no `configure`, which some patches change. The first run of `bin/check` for a record fetches Ruby's repository at that commit, an image from Docker Hub, and the bundled gems, and keeps the tarball in `tmp/`, so a later run of the same record makes nothing. A new record makes the next run make a new tarball, and a new commit of outfit-rb/build-tools in `.github/workflows/ci.yml` makes it fetch that commit.

To check against a tarball you made another way, such as the artifact of a CI run, give it to `bin/check --master-source PATH`.
