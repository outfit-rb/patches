# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `4.1/main-android-executed-path.patch`, in Android's series. The ruby program takes its prefix from the path it was run as, such as `ROOT/bin/ruby` for a link to the program in the ruby's `bin/`, in place of the path of `libruby.so` in the app's folder of native libraries. A Ruby that an app starts through such a link loads Ruby's library, RubyGems, and the extensions from `ROOT/lib/ruby`.
- `4.1/openssl-bundled-cert-file.patch`, in the series of the phones and musl Linux, `4.1/openssl-windows-bundled-cert-file.patch`, in Windows', and `4.1/openssl-bundled-cert-file-fallback.patch`, in those of macOS and glibc Linux. Each has `openssl.rb` tell OpenSSL, before it loads the extension, where the CA certificates a ruby carries are, for an OpenSSL patched with `openssl/3.5`: the first two set `PORTABLE_RUBY_SSL_CERT_FILE` to the file in `SSL_CERT_FILE`, or else to the ruby's `libexec/cert.pem`, or on Windows to `etc/ssl/cert.pem` in Ruby's library folder; the third sets `SSL_CERT_FILE` to the ruby's `libexec/cert.pem` where the computer has none of the CA certificate files that OpenSSL looks for and neither `SSL_CERT_FILE` nor `SSL_CERT_DIR` is set.
- `openssl/3.5`, a line of patches to OpenSSL's source, laid out as a line of Ruby's patches is, with a series for every platform that has one in `4.1`, proven against the release of OpenSSL in its `source.yml`. `portable-ruby-ssl-cert-file.patch`, for the phones, Windows, and musl Linux, has OpenSSL read its default CA certificate file from `PORTABLE_RUBY_SSL_CERT_FILE` in place of `SSL_CERT_FILE`. `system-default-cert-paths.patch`, for macOS and glibc Linux, has OpenSSL take as its default CA certificate file and folder the first of the computer's that the process can read.
- `4.1/master.yml`, the record of a commit of Ruby's master. It holds the commit's whole hash as `revision`, its `date`, Ruby's `version` at it, the container `image` that makes Ruby's source from it, and the SHA-256 of the commit's files and of each bundled gem, so that anyone can make the same source later. Every series of `4.1` applies to Ruby's source at that commit, as well as to the release that `4.1/source.yml` pins. Ruby's repository holds no `configure`, which some patches change, so the source is made as Ruby makes its snapshots, from the record, with `.github/scripts/ruby-source.sh make` of outfit-rb/build-tools. Each day a workflow moves the record to master's newest commit once every series applies to it, and into the folder of the next line once master's version is of that line.
- `4.1/ruby-embed-ssl-cert-file.patch`, in every series, and with it a series for each of `arm64-darwin`, `x86_64-linux`, `aarch64-linux`, `x86_64-linux-musl`, and `aarch64-linux-musl`. It adds `ruby_embed_ssl_cert_file` to libruby: a program that embeds Ruby sets it, before Ruby starts, to the CA certificate file that `OpenSSL::X509::Store#set_default_paths` loads in place of OpenSSL's default certificate file, and that `OpenSSL::X509::DEFAULT_CERT_FILE` is set to, with nothing in the environment of the Ruby it runs. OpenSSL takes that file whatever the environment holds.

### Removed

- `4.1/load-linked-extensions.patch`, from the iOS and Android series. It held a change to how `require` finds an extension that a program links into its binary and registers with Ruby. Outfit's iOS and Android rubies ship each extension as a separate dynamic library, so the patch had none to find there. Prism, the one extension Ruby links into its library, loads without the patch.
