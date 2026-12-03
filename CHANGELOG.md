# Changelog

## Unreleased

- Installer now adds a GitHub Actions CI workflow and Dependabot config. The
  CI template existed before but was never installed, and pointed at
  `.github/ci.yml` where GitHub doesn't look for workflows. CI runs on the
  Elixir/OTP minor versions the installer ran with.
- Installer asks whether to add these optional workflows, or takes
  `--weekly-ci`, `--hex-release` and `--docs-refresh` (`--yes` accepts all):
  - `weekly.yml` runs CI weekly, plus a job on the newest Elixir and
    Erlang/OTP releases, release candidates included.
  - `release.yml` publishes to Hex and creates a GitHub release when a `v*`
    tag is pushed, after running CI and checking the tag against `mix.exs`.
    Supports Hex Workload Identity or a `HEX_API_KEY` secret.
  - `docs.yml`, only offered with `release.yml`, weekly rebuilds and
    republishes the docs of tagged releases on Hex that were built with an
    older ExDoc.
- Each workflow is also its own Igniter task, to add later or compose:
  `nstandard.gen.ci`, `nstandard.gen.weekly_ci`, `nstandard.gen.hex_release`
  and `nstandard.gen.docs_refresh`. `nstandard.install` composes them.
- The installer only adds. What a project already has stays as it is, and a
  second run changes nothing and prints nothing:
  - A license is never added next to another one. `LICENSE`, `LICENCE`,
    `COPYING` or `UNLICENSE` with any extension or suffix and a REUSE
    `LICENSES` directory all count, and so does `licenses` in `mix.exs` naming
    something other than Apache-2.0. Before, only `LICENSE.md` counted, so an
    MIT project with a `LICENSE` file got the Apache-2.0 text beside it.
  - `licenses: ["Apache-2.0"]` is only put in `package` when that is the
    project's license. Otherwise a notice asks you to set it.
  - No `.cspell.json` is added when there is a cspell config under any name
    cspell reads (`cspell.json`, `cspell.config.yaml`, `.vscode/cspell.json`,
    a `cspell` section in `package.json` and so on). cspell would have read
    the new file in place of the project's own.
  - Existing files are kept: Igniter's `on_exists: :warning` warned but still
    overwrote files on disk. A changelog under another name (`CHANGES.md`,
    `HISTORY.md`, `NEWS`) and workflows or Dependabot config with a `.yaml`
    extension count as existing.
  - Linter deps already in `mix.exs` are kept with their version, source and
    options, also with `--yes`. Igniter asked whether to replace them and
    failed without a terminal.
  - A `precommit` alias that was already there keeps the environment it ran
    in. The installer used to set it to `:test` regardless.
  - Keyword lists written inline in `project/0`, such as
    `aliases: [setup: ...]` or `dialyzer: [flags: ...]`, get the new keys
    added to them. Before, an unused `def aliases` was added beside them.
- Warnings are for what keeps the linters from running, and say what to
  change: a `check` alias that was already there and leaves linters out, a
  linter dep limited to an environment that `mix check` or `mix precommit`
  doesn't run in, a `.credo.exs` of your own, or a part of `mix.exs` the
  installer couldn't edit, with the code to add by hand. That last case used
  to stop the whole installer.
- Adding `weekly.yml` or `release.yml` warns when an existing `ci.yml` has no
  `workflow_call` trigger, which they need to run it.
- Actions in the workflows are pinned to commit SHAs, and Dependabot now
  also updates GitHub Actions.
- Fix the generated `.credo.exs` crashing credo: `UnsafeToAtom` needs a
  keyword list of params, not `true`.

## 0.5.0

- Installer now adds `:nstandard` to the host project with `runtime: false`
  (via Igniter's `dep_opts`). Nstandard only provides installer-time tooling,
  so it never needs to start as an application.
- Bump spellweaver constraint to `~> 0.1.8` (in both the host installer and
  nstandard's own deps). 0.1.7 had a `bun add` bootstrap bug that made
  `mix spellweaver.check` fail with a missing `priv/bun/package.json`.
- Add an integration test that runs `mix igniter.new --install nstandard@path:.`
  against the working tree and asserts `mix check` passes end-to-end on the
  generated project. Requires the `igniter_new` archive to be installed.

## 0.4.0

- Refresh deps (spellweaver, credo, dialyxir, ex_doc, igniter).
- Pass `--strict` to credo in default aliases so the strict mode (already set
  in the generated `.credo.exs`) is obvious at the call site.
- Fill out the CI template to match `mix check`: `hex.audit`, `credo --strict`,
  `spellweaver.check`, and `dialyzer` now run on the lint matrix row, and the
  build cache covers `_build` so the dialyzer PLT survives between runs.

## 0.3.0

- Improve how Igniter installer handles aliases.
- Make library compatible with precommit convention from phoenix.

## 0.2.0

- Update all linters to recent version.
- Igniter installer will now add default .cspell.json to make it less annoying.
- Igniter installer will now add default config for :bun to avoid a warning from spellweaver.

## 0.1.0

Initial release. Created the library with an install task that should inject
the desirable good practices and nuisance setup stuff for a typical library.

## 0.1.1

- Add hex.audit to default checks.
- Add spellweaver.check to default checks.
- Upgrade spellweaver to a version that is less messy.
