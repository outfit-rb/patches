# Outfit's patches to Ruby's source

[![CI](https://github.com/outfit-rb/patches/actions/workflows/ci.yml/badge.svg?branch=trunk)](https://github.com/outfit-rb/patches/actions/workflows/ci.yml?query=branch%3Atrunk)

Patches to CRuby's source, and to the source of the OpenSSL that CRuby's openssl extension links, for building a ruby for iOS, Android, Windows, macOS, and Linux. Each patch is a plain diff that `git apply` applies, and it begins with a header that says what goes wrong without it, which platforms it's for, and the lines of source and documentation that show why.

[Outfit](https://github.com/outfit-rb/.github/blob/trunk/docs/README.md) builds its rubies with these patches. They're for anyone who builds a ruby, too: for an app on a phone, with MSYS2's toolchains on Windows, or to run from any folder it's moved to.

On iOS, Android, and Windows, CRuby as Ruby's maintainers publish it doesn't build or doesn't run: `configure` refuses an iOS target, Android ends an app's process when it calls `setuid`, and on Windows CRuby fails to load a script whose folder's name the locale's code page can't hold: the console's code page when there is a console, and the ANSI code page when there isn't. On macOS and Linux, CRuby builds and runs, and the patches are for a ruby that moves: with them, OpenSSL trusts the computer's CA certificates, or else the ones the ruby carries, and on Linux, CRuby takes its prefix from the path it was started by when its library sits apart from the ruby's other files. A few patches add a variable that a program that embeds CRuby can set before CRuby starts, such as `ruby_embed_ssl_cert_file`. [About Outfit's changes to Ruby's source](https://github.com/outfit-rb/.github/blob/trunk/docs/explanation/changes-to-rubys-source.md) explains why each kind of change exists, and how long it lasts.

## How it compares

- **Patch files, not build code.** [xord/cruby](https://github.com/xord/cruby) makes its changes to CRuby for iOS in its `Rakefile`, and [jdx/ruby](https://github.com/jdx/ruby) makes its changes to OpenSSL's source and to `openssl.rb` in its `libexec/package.rb`, so you take one of their changes by running their build or porting their code. Here you take one by applying its file with git.
- **Each with its reasons.** [termux-packages](https://github.com/termux/termux-packages/tree/master/packages/ruby) keeps bare diffs for Termux's ruby package, some with `@TERMUX_PREFIX@` in them for Termux's build to fill in. Each patch here applies as it stands, and opens with its reasons and sources.

## A first example

This example applies the patches for `x86_64-linux` to the source of the Ruby release that they're for. You need git and curl.

Clone this repository:

```console
$ git clone https://github.com/outfit-rb/patches.git
```

`patches/4.1/series.yml` lists each platform's patches, in the order to apply them, by their file names without `.patch`. For `x86_64-linux`, it lists:

```yaml
x86_64-linux:
  - ruby-embed-ssl-cert-file
  - openssl-bundled-cert-file-fallback
  - ruby-executed-path-prefix
```

Download the release listed in `patches/4.1/source.yml`, check it against the SHA-256 listed there, and unpack it:

```console
$ curl -fsSLO https://cache.ruby-lang.org/pub/ruby/4.1/ruby-4.1.0-preview2.tar.gz
$ echo "1a7e6b5f74dd41f4ead4b7a5834a7bd824dbb9dccc44c209a94d890872eece4c  ruby-4.1.0-preview2.tar.gz" | sha256sum --check
ruby-4.1.0-preview2.tar.gz: OK
$ tar -xzf ruby-4.1.0-preview2.tar.gz
```

In the tree of Ruby's source, apply each patch, in order:

```console
$ cd ruby-4.1.0-preview2
$ git apply -v ../patches/4.1/ruby-embed-ssl-cert-file.patch
Checking patch ruby.c...
Checking patch ext/openssl/ossl_x509.h...
Checking patch ext/openssl/ossl_x509.c...
Checking patch ext/openssl/ossl_x509store.c...
Applied patch ruby.c cleanly.
Applied patch ext/openssl/ossl_x509.h cleanly.
Applied patch ext/openssl/ossl_x509.c cleanly.
Applied patch ext/openssl/ossl_x509store.c cleanly.
$ git apply -v ../patches/4.1/openssl-bundled-cert-file-fallback.patch
Checking patch ext/openssl/lib/openssl.rb...
Applied patch ext/openssl/lib/openssl.rb cleanly.
$ git apply -v ../patches/4.1/ruby-executed-path-prefix.patch
Checking patch ruby.c...
Applied patch ruby.c cleanly.
```

The tree doesn't have to be a git repository. Configure and build CRuby from it as you would without the patches. Patched, `openssl.rb` leaves `SSL_CERT_FILE` unset wherever the computer has one of the four CA certificate files that OpenSSL looks for once it's built with the same platform's series in `openssl/3.5`. Apply that series to OpenSSL's source too, as [How to apply a platform's patches to Ruby's source](https://github.com/outfit-rb/.github/blob/trunk/docs/how-to/apply-a-series.md) shows.

## Compatibility

Each folder of patches is for one line of Ruby, such as `4.1` for every release of Ruby 4.1, or one line of OpenSSL, such as `openssl/3.5`. Every series applies to the release in its folder's `source.yml`, and the series of the line that Ruby's master is of apply as well to Ruby's source at the commit in that folder's `master.yml`.

| Platform, as RubyGems names it | For |
| - | - |
| `ios` | iPhone, iPad, and the iOS Simulator, in an app |
| `android` | Android, in an app |
| `x64-mingw-ucrt`, `aarch64-mingw-ucrt` | Windows, x64 and ARM64 |
| `arm64-darwin` | macOS on Apple silicon |
| `x86_64-linux`, `aarch64-linux` | Linux with glibc, x86_64 and ARM64 |
| `x86_64-linux-musl`, `aarch64-linux-musl` | Linux with musl, x86_64 and ARM64 |

Outfit has no patches for a platform that `series.yml` doesn't list. The lists for iOS and Windows in `openssl/3.5/series.yml` are empty: their OpenSSL is built from its source as it is.

Take the patches from a commit at which `source.yml` or `master.yml` lists the source you build: `git apply` refuses a patch whole when a line of its context differs from your source, and changes nothing.

## Usage

To build a ruby with these patches:

1. **Find the platform's series** in `series.yml`, in the folder of the line of Ruby you build, and in the folder in `openssl/` of the line of OpenSSL you build.
2. **Apply each series, in order,** with `git apply`: Ruby's to Ruby's source, and OpenSSL's to OpenSSL's source. Then build OpenSSL, and CRuby's openssl extension against it, as you would without the patches.
3. **When git can't apply a patch,** check your source against the folder's `source.yml` or `master.yml`. [When git can't apply a patch](https://github.com/outfit-rb/.github/blob/trunk/docs/how-to/apply-a-series.md#when-git-cant-apply-a-patch) shows git's message, and what it means.
4. **To apply a series from a build tool written in Ruby,** call `Series`, in [`lib/series.rb`](lib/series.rb), which [`sig/series.rbs`](sig/series.rbs) documents. It's under a different license from the patches; see [License](#license).
5. **In a program that embeds CRuby,** set the variables the patches add before CRuby starts. [What a program that embeds a patched ruby sets](https://github.com/outfit-rb/.github/blob/trunk/docs/reference/patches.md#what-a-program-that-embeds-a-patched-ruby-sets) describes each.

To see what every patch changes, one line each, read the `Subject:` lines of their headers, in your clone of this repository:

```console
$ grep '^Subject:' 4.1/*.patch openssl/*/*.patch
4.1/compilers-android-tls-alias.patch:Subject: Give no second name to a thread-local variable on Android
4.1/configure-android-target-once.patch:Subject: Name Android once in an Android target's platform
4.1/configure-android-unversioned-libruby.patch:Subject: Name Android's shared libruby without a version
4.1/configure-macos-check-on-macos.patch:Subject: Check the macOS version only for a macOS target
4.1/dir-iftodt.patch:Subject: Read each directory entry's type from d_type where IFTODT is missing
4.1/file-getgroups-failure.patch:Subject: Answer that the process is in no other group where getgroups fails
4.1/file-linux-types.patch:Subject: Include the Linux kernel's integer types where musl's sys/stat.h leaves them out
4.1/openssl-android-default-cert-file.patch:Subject: Let OpenSSL read SSL_CERT_FILE and SSL_CERT_DIR in an Android app
4.1/openssl-bundled-cert-file-fallback.patch:Subject: Fall back on the CA certificates a ruby carries where the computer has none
4.1/openssl-bundled-cert-file.patch:Subject: Point OpenSSL at the CA certificates an iOS ruby carries
4.1/openssl-windows-bundled-cert-file.patch:Subject: Point OpenSSL at the CA certificates a Windows ruby carries
4.1/openssl-windows-winsock-first.patch:Subject: Link the openssl extension with Winsock before Ruby's DLL
4.1/prism-embed-source-path.patch:Subject: Let an Android embedder name the file Prism reads for a path
4.1/process-android-unprivileged-ids.patch:Subject: Answer Android's forbidden ID calls as Linux answers an unprivileged process
4.1/process-fork-child-exit.patch:Subject: End a forked child with _exit after Ruby's cleanup
4.1/psych-given-libyaml.patch:Subject: Build psych against the libyaml a build names
4.1/ruby-embed-libruby-path.patch:Subject: Let an embedder say where libruby is
4.1/ruby-embed-source-path.patch:Subject: Let an Android embedder name the file parse.y's reader reads
4.1/ruby-embed-ssl-cert-file.patch:Subject: Let an embedder name OpenSSL's default CA certificate file
4.1/ruby-executed-path-prefix.patch:Subject: Let a load-relative ruby on Linux take its prefix from the path it was started by
4.1/ruby-windows-load-path-encoding.patch:Subject: Give Ruby's $LOAD_PATH entries an encoding whatever the locale's code page
4.1/ruby-windows-script-name-encoding.patch:Subject: Keep a script's name in UTF-8 where the locale's code page lacks it
4.1/setproctitle-phones.patch:Subject: Write $0 where a phone's kernel reads a process's name
4.1/umask-permission-bits.patch:Subject: Give umask(2) only a mask's permission bits
4.1/vm-dump-without-system.patch:Subject: Compile vm_dump.c where the C library has no system()
openssl/3.5/system-default-cert-paths.patch:Subject: Look for the default CA certificates where the computer keeps them
```

The rest of each header says what goes wrong without the patch, and lists its `Platforms:` and its `Sources:`, each source with its version or line. [A patch's header](https://github.com/outfit-rb/.github/blob/trunk/docs/reference/patches.md#a-patchs-header) describes each part.

## Documentation

- [How to apply a platform's patches to Ruby's source](https://github.com/outfit-rb/.github/blob/trunk/docs/how-to/apply-a-series.md): a platform's series for Ruby's source and for OpenSSL's, what to do when a patch doesn't apply, and applying them from a build tool written in Ruby.
- [Outfit's patches](https://github.com/outfit-rb/.github/blob/trunk/docs/reference/patches.md): the files in a line's folder, which sources its series apply to and how to make Ruby's source at the commit in `master.yml`, a patch's header, the variables a program that embeds a patched ruby sets, and where a patched ruby's OpenSSL finds CA certificates.
- [About Outfit's changes to Ruby's source](https://github.com/outfit-rb/.github/blob/trunk/docs/explanation/changes-to-rubys-source.md): why Outfit changes Ruby's source and OpenSSL's, why each change is a patch, and when Outfit drops one.
- [`CHANGELOG.md`](CHANGELOG.md): the patches added and removed, and what changed for the platforms that take them.
- [Outfit's documentation](https://github.com/outfit-rb/.github/blob/trunk/docs/README.md): Outfit's rubies, which are built with these patches.

## Getting help

Ask on the [Outfit forum](https://forum.setdef.com/c/outfit/20), for questions and problems alike. Say which patch you applied, to which source, what you ran, and what git printed. Report a security vulnerability privately, as [`SECURITY.md`](SECURITY.md) says, never on the forum.

## Contributing

Read [`CONTRIBUTING.md`](CONTRIBUTING.md) before you change anything here, and [the contributor documentation](docs/contributors/README.md) for the tools that check a change before its push.

## License

The patches are under [MIT-0](LICENSES/MIT-0.txt), which asks nothing of you, not even a notice. A few patches also hold code from another project, under that project's license, and the `SPDX-` lines at the end of such a patch's header list that license and the code's copyright. To list those patches, in your clone of this repository:

```console
$ grep 'SPDX-License-Identifier' 4.1/*.patch openssl/*/*.patch
4.1/openssl-bundled-cert-file-fallback.patch:SPDX-License-Identifier: BSD-2-Clause
4.1/openssl-bundled-cert-file.patch:SPDX-License-Identifier: BSD-2-Clause
4.1/openssl-windows-bundled-cert-file.patch:SPDX-License-Identifier: BSD-2-Clause
4.1/vm-dump-without-system.patch:SPDX-License-Identifier: MIT
openssl/3.5/system-default-cert-paths.patch:SPDX-License-Identifier: BSD-2-Clause
```

[BSD-2-Clause](LICENSES/BSD-2-Clause.txt) asks whoever ships that code in binary form, such as in a ruby built with the patch, to reproduce its copyright notice, listed in the header's `SPDX-SnippetCopyrightText` lines, with the license's conditions and disclaimer. [MIT](LICENSES/MIT.txt) asks that its notice be included in all copies or substantial portions of the code.

The code that checks the patches, in `bin/`, `lib/`, and `test/`, `lib/series.rb` included, is under [AGPL-3.0-or-later](LICENSES/AGPL-3.0-or-later.txt), and the documentation in Markdown files, this README included, under [CC-BY-SA-4.0](LICENSES/CC-BY-SA-4.0.txt). [`REUSE.toml`](REUSE.toml) declares each file's license.

## How this was made

I use three words for how code and prose comes to exist. Code or prose I wrote, I typed by hand, with nothing generated. Code or prose I wrought, an AI agent generated while I iterated with it, and I reviewed every change before committing it, so I take responsibility for every diff. Code or prose I requested, an agent built with little or no review from me, in the style of a "dark factory."

The patches, the code and tests that check them, the changelog, the decision record, and this README were requested: agents built them from my goals and decisions, with little review of the diffs. In place of review, the project's rules require that every patch's header give its reason, platforms, and sources, that every platform's series apply, patch by patch in order, to each source its folder's records list, that a test cover every change in behavior, and that every check pass before each push. [declare-ai.org](https://declare-ai.org/1.0.0/total.html).
