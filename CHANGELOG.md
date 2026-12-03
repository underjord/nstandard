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
- Re-running the installer no longer replaces files that already exist, such
  as a customized `.credo.exs`. Igniter's `on_exists: :warning` warned but
  still overwrote files on disk.
- Adding `weekly.yml` or `release.yml` warns when an existing `ci.yml` has no
  `workflow_call` trigger, which they need to run it.
- `--yes` now also replaces linter deps already in `mix.exs`, such as an older
  `ex_doc`. Igniter asked anyway and failed without a terminal.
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
