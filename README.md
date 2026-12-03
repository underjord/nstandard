# Nstandard

A library for easily setting up a library that follows good standard practices.

Linting, CI (via GitHub Actions), preparing for publishing to Hex and a bunch
of other busy-work that most would prefer not to do.

## Installation

In your library project:

```
mix archive.install hex igniter_new
mix igniter.install nstandard
```

It asks which optional GitHub Actions workflows you want (see below), then
prompts you about the changes it wants to make. To answer up front, pass
`--weekly-ci`, `--hex-release` and `--docs-refresh`, or their `--no-` forms.
`--yes` accepts all of them.

## Existing projects

The installer only adds what is missing, so it is safe to run on a project
that has been around for a while, and to run again later:

- Files you have are kept. That includes a license under any common name
  (`LICENSE`, `LICENCE.txt`, `COPYING`, a REUSE `LICENSES` directory), a
  changelog, and a cspell config under any name cspell reads. No Apache-2.0
  text or `licenses: ["Apache-2.0"]` is added to a project under another
  license.
- In `mix.exs`, keys that are set, aliases and deps that are there stay as
  they are, whichever version or options the deps have.

When something it kept means the linters won't run, the warnings at the end
say what and how to fix it: a `check` alias without the linters, for example,
or credo with `only: :dev` while `mix precommit` runs in `:test`. The same
goes for a `mix.exs` it can't edit: you get the code to add by hand.

## Usage

Most of it is config. The CI should run automatically.

You also get an alias for running the linters:

```sh
mix check
```

## GitHub Actions

The installer adds workflows to `.github/workflows/`. They run on the Elixir
and Erlang/OTP minor versions you ran the installer with.

- `ci.yml` lints and tests pull requests and pushes to `main`. Always added.
- `weekly.yml` (asked, `--weekly-ci`) runs CI weekly, plus a job on the newest
  Elixir and Erlang/OTP releases, release candidates included, so upcoming
  breakage shows up early.
- `release.yml` (asked, `--hex-release`) publishes to Hex when you push a
  version tag. It runs CI, checks that the tag matches the version in
  `mix.exs`, runs `mix hex.publish`, and creates a GitHub release with that
  version's section of `CHANGELOG.md` as the notes.
- `docs.yml` (asked after yes to Hex release, `--docs-refresh`) keeps the docs
  of older releases current with ExDoc. Each week it looks up which ExDoc
  built the docs of each release on Hex. Releases built with an older ExDoc
  that have a matching `vX.Y.Z` tag get their docs rebuilt from the tag with
  the newest ExDoc its `mix.exs` allows, then republished.

`.github/dependabot.yml` keeps your Hex dependencies and the actions these
workflows use up to date.

Each workflow is also a task of its own, to add it later or to compose from
another installer with `Igniter.compose_task/2`:

```sh
mix nstandard.gen.ci
mix nstandard.gen.weekly_ci      # also adds ci.yml
mix nstandard.gen.hex_release    # also adds ci.yml
mix nstandard.gen.docs_refresh
```

They leave files you already have as they are. `weekly.yml` and
`release.yml` run `ci.yml`, so an existing `ci.yml` needs a `workflow_call`
trigger; you get a warning when it has none.

### Releasing

Bump the version in `mix.exs`, add a section for it to `CHANGELOG.md`, commit,
then tag and push:

```sh
git tag v1.2.3
git push origin v1.2.3
```

### Hex credentials

The first release of a new package has to be published from your machine with
`mix hex.publish`. After that, the release and docs workflows publish with
either of these:

- **Workload Identity (recommended):** no stored secret. On the package's
  page on hex.pm, add a workload identity for this repository with workflow
  `release.yml` and environment `hex`, then a second one with workflow
  `docs.yml`. Hex matches the workflow file name exactly.
- **API key:** add a key with write access as the `HEX_API_KEY` repository
  secret. It is used whenever it is set.

Both publishing jobs run in the `hex` GitHub environment. Add protection rules,
such as required reviewers, under Settings → Environments to gate them.

GitHub disables scheduled workflows in public repositories after 60 days without
activity, so the weekly runs stop if the project goes quiet. Re-enable them on
the Actions tab.
