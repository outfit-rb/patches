# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Removed

- `4.1/load-linked-extensions.patch`, from the iOS and Android series. It held a change to how `require` finds an extension linked into Ruby's library, and a ruby whose extensions are each a separate dynamic library has none to find.
