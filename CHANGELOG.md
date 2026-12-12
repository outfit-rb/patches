# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `4.1/ruby-embed-ssl-cert-file.patch`, in every series, and with it a series for each of `arm64-darwin`, `x86_64-linux`, `aarch64-linux`, `x86_64-linux-musl`, and `aarch64-linux-musl`. It adds `ruby_embed_ssl_cert_file` to libruby: a program that embeds Ruby sets it, before Ruby starts, to the CA certificate file that `OpenSSL::X509::Store#set_default_paths` loads in place of OpenSSL's default certificate file, and that `OpenSSL::X509::DEFAULT_CERT_FILE` is set to, with nothing in the environment of the Ruby it runs. OpenSSL takes that file whatever the environment holds.

### Removed

- `4.1/load-linked-extensions.patch`, from the iOS and Android series. It held a change to how `require` finds an extension that a program links into its own binary and registers with Ruby. Outfit's iOS and Android rubies ship each extension as a separate dynamic library, so the patch had none to find there. Prism, the one extension Ruby links into its library, loads without the patch.
