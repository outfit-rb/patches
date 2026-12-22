# Outfit's patches

Outfit's changes to the source of [Ruby](https://www.ruby-lang.org/) and of [OpenSSL](https://openssl-library.org/), as patch files that `git apply` takes, each with its reason and sources at its top. They are for anyone who builds Ruby from source, with or without the rest of [Outfit](https://github.com/outfit-rb).

## Documentation

- [Patches](https://github.com/outfit-rb/.github/blob/trunk/docs/reference/patches.md): what each patch changes, which platforms take it, and the source each series is proven to apply to.
- [How to apply a series of patches](https://github.com/outfit-rb/.github/blob/trunk/docs/how-to/apply-a-series.md) and build Ruby yourself.
- [Changes to Ruby's source](https://github.com/outfit-rb/.github/blob/trunk/docs/explanation/changes-to-rubys-source.md): why Outfit patches Ruby, and how it decides what to change.
- [Contributor documentation](docs/contributors/README.md): what to install to check a patch, and the decision behind patch files.
- [Changelog](CHANGELOG.md): the patches added, changed, and removed.
- [Get help](https://github.com/outfit-rb/.github/blob/trunk/docs/README.md#get-help) with a question or a problem.

Report a vulnerability privately, as the [security policy](SECURITY.md) says. To change a patch, read [CONTRIBUTING.md](CONTRIBUTING.md).

## License

The patches are under [MIT-0](LICENSES/MIT-0.txt), and some have code from other projects, whose licenses require more: see [the patches' licenses](https://github.com/outfit-rb/.github/blob/trunk/docs/reference/patches.md#licenses). The code that checks them is under [AGPL-3.0-or-later](LICENSES/AGPL-3.0-or-later.txt), and the documentation under [CC-BY-SA-4.0](LICENSES/CC-BY-SA-4.0.txt). [`REUSE.toml`](REUSE.toml) gives the license of every file.

## How this was made

I use three words for how code and prose comes to exist. Code or prose I wrote, I typed by hand, with nothing generated. Code or prose I wrought, an AI agent generated while I iterated with it, and I reviewed every change before committing it, so I take responsibility for every diff. Code or prose I requested, an agent built with little or no review from me, in the style of a "dark factory."

The patches, the code and tests that check them, and this README were requested. Agents built them from my goals and decisions, with little review of the diffs. In place of review, the project's rules require every change to pass `bin/check` before its push: the tests, every platform's series applied to the source it is for, and a check of every file's copyright and license. [declare-ai.org](https://declare-ai.org/1.0.0/total.html).
