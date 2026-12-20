# Contributing

Thank you for your interest in the Galette mobile application!

- **Bugs** are reported with the [issue form](https://github.com/galette/mobile/issues/new/choose), in English or French.
- **Ideas** are shared and voted for on [ideas.galette.eu](https://ideas.galette.eu).
- **Questions** are asked in the [discussions](https://github.com/orgs/galette/discussions/categories/q-a).
- **Vulnerabilities** are [reported privately](SECURITY.md), never in a public issue.

## Pull requests

Please open an issue before working on anything but a small fix, so that we can agree on the direction first.

1. Set up the project as explained in the [README](README.md).
2. Create a branch from `main`, and keep each commit to a single change. Write code, comments and commit messages in English.
3. Add tests for what you change. Texts shown to users go in `lib/l10n/app_en.arb`, and in `lib/l10n/app_fr.arb` if you speak French.
4. Run the checks listed in the README: pull requests go through the same ones.
5. Open the pull request against `main`. It needs an approval, and is merged without a merge commit: rebase your branch rather than merging `main` into it.

Please check the license of any code or asset you bring: the application is distributed through stores thanks to an [additional permission](LICENSE-EXCEPTION.md), which third party GPL code does not grant.

Contributions are accepted under the terms described in the [README](README.md#license).
