# Proposal

Does not touch `lib/`. No gem release, no semver bump.

## Why

Nothing in greeter-core checks its dependencies for known advisories, nothing
updates them, and every GitHub Action in `ci.yml` is referenced by a movable tag
(`actions/checkout@v5`, `ruby/setup-ruby@v1`, and the one that holds the
greeter-docs dispatch private key, `actions/create-github-app-token@v3`).
`adopt-live-docs` recorded that last one as accepted risk S9 and left pinning to
this change.

## What Changes

- CI: a new job named "Security Test" runs `bundle install`, then
  `bundle exec bundle-audit check --update`, and fails on any advisory, naming
  the gem and the advisory. greeter-core is a gem and `Gemfile.lock` is
  gitignored, so the job audits the lockfile that `bundle install` creates in
  CI (the latest resolution), not a committed one.
- `Gemfile`: add `bundler-audit` to the development group.
- `.github/dependabot.yml`: `bundler` and `github-actions`, both weekly, minor
  and patch updates grouped, label `dependencies`.
- Every action in `.github/workflows/*.yml` pinned to a full 40-character
  commit SHA with the exact tag in a trailing comment, including `actions/*`
  and `github/*`. The owner runs `pinact` to do the pinning; tasks.md says
  which edits the implementation makes by hand (none that pin).
- CI: the `lint` job installs pinact (`go install
  github.com/suzuki-shunsuke/pinact/v5/cmd/pinact@v5.0.2` after a pinned
  `actions/setup-go`) and runs `pinact run --fix=false --no-api -e
  '^greeterhq/greeter-acceptance/'`, which fails when an action is referenced
  by tag only.
- Reusable workflows from `greeterhq/greeter-acceptance` stay on a suite tag
  (`vX.Y.Z`), not a SHA, so the rule matches the other repos. greeter-core uses
  none today; the exclusion stays.
- RSpec: new specs read `ci.yml` and `dependabot.yml` as YAML. The advisory and
  tag-only behaviours are proved with fixtures (a fixture `Gemfile.lock` with a
  known-vulnerable gem version and a fixture advisory database; fixture
  workflows with a tag-only action), with no network in RSpec.
- RSpec: a spec that `greeter-core.gemspec` declares zero runtime dependencies.
- `bin/check-action-pins` (stdlib Ruby, not packaged): the pin rule the specs
  run against fixtures and the real workflows. Open question 1 in design.md.

## Capabilities

### New Capabilities
- `dependency-scanning`: advisory scanning in CI, commit-SHA pinning of
  actions with its lint, Dependabot coverage, and the zero-runtime-dependency
  guarantee of the gemspec.

### Modified Capabilities
<!-- None. Existing requirements are unchanged. -->

## Non-goals

- Any change to `lib/` or to the gemspec.
- Committing `Gemfile.lock`, or auditing consumers' lockfiles (each consuming
  app scans its own).
- Gating `publish` on the new job (open question 3).
- Auto-merging Dependabot PRs.
- Scanning code (SAST), container images or secrets; Talisman stays as is.
- Running pinact or hand-pinning actions in this change's implementation.
- Dependency scanning in the other greeterHQ repos.

## Consumers affected

- greeter-cli, greeter-http, greeter-acceptance: none. The gem API and its
  dependency list (none at runtime) are unchanged.
- greeter-acceptance: the suite-tag rule for its reusable workflows is
  recorded here so all repos match; nothing is consumed today.

## Impact

- `.github/workflows/ci.yml` (new job, lint steps, all `uses:` pinned),
  `.github/dependabot.yml` (new), `Gemfile`, `bin/check-action-pins` (new),
  `.rubocop.yml` (exclusions for the new tooling specs), `.talismanrc`
  checksums, README note.
- New specs and fixtures under `spec/`; one hand-written row per new heading
  added to `spec/support/slug_spec.rb`, so the suite stays green after archive.
- Repo configuration for the maintainer: Dependabot enabled for the repository
  (version updates read `.github/dependabot.yml`).
