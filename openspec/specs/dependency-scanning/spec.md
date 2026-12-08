# dependency-scanning Specification

## Purpose
Keeps greeter-core's dependencies and CI actions free of known advisories and
moving references, and keeps the gem free of runtime dependencies.

## Requirements

### Requirement: CI fails on a known advisory
A CI job named "Security Test" SHALL run `bundle install`, then
`bundle exec bundle-audit check --update`, against the lockfile that install
creates (`Gemfile.lock` is gitignored). It SHALL fail when any gem in that
lockfile has a known advisory, and the output SHALL name the gem and the
advisory. `publish` SHALL NOT run unless this job succeeded.

#### Scenario: Advisory in the lockfile fails and is named
- **WHEN** bundler-audit checks a fixture `Gemfile.lock` that pins a gem version covered by an advisory in a fixture advisory database, with no network
- **THEN** it exits non-zero and its output names that gem, its version and the advisory id
- Maps to: `spec/advisory_scan_spec.rb`

#### Scenario: Security Test job audits the installed lockfile
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** the job named "Security Test" has `permissions: {contents: read}` and no `needs` (it does not wait for `lint`), runs `bundle install` before `bundle exec bundle-audit check --update` without `bundler-cache`, passes no `--ignore`, does not set `continue-on-error`, and has no `${{` expression in any `run:` step
- Maps to: `spec/security_ci_spec.rb`

#### Scenario: Publish waits for the Security Test job
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** the `publish` job's `needs` include the "Security Test" job as well as `functional` and `performance`
- Maps to: `spec/security_ci_spec.rb`

### Requirement: Every action is pinned to a commit SHA
Every `uses:` in `.github/workflows/*.yml` SHALL reference a full 40-character
commit SHA followed by the exact tag in a comment, and the `lint` job SHALL fail
when an action is referenced by tag only. Reusable workflows from
`greeterhq/greeter-acceptance` are excluded from the SHA rule and SHALL stay on
a suite tag `vX.Y.Z`.

#### Scenario: Tag-only action fails the pin check
- **WHEN** the pin check runs on a fixture workflow with `uses: actions/checkout@v5`
- **THEN** it exits non-zero and names the file, the line and the action
- Maps to: `spec/bin/check_action_pins_spec.rb`

#### Scenario: SHA without an exact tag comment fails the pin check
- **WHEN** the pin check runs on a fixture workflow whose action is pinned to a 40-character SHA but has no `# vX.Y.Z` comment, or a SHA shorter than 40 characters
- **THEN** it exits non-zero and names the file, the line and the action
- Maps to: `spec/bin/check_action_pins_spec.rb`

#### Scenario: Acceptance reusable workflows stay on a suite tag
- **WHEN** the pin check runs on fixture workflows that call a `greeterhq/greeter-acceptance` reusable workflow at `@v1.2.3`, at `@main`, and at a SHA
- **THEN** only the `@v1.2.3` one is accepted, and the other two are reported with file, line and action
- Maps to: `spec/bin/check_action_pins_spec.rb`

#### Scenario: Workflows in this repo pin every action
- **WHEN** the pin check runs on every file in `.github/workflows/`
- **THEN** it reports no problem
- Maps to: `spec/security_ci_spec.rb`

#### Scenario: Lint job installs and runs pinact
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** the `lint` job uses `actions/setup-go`, then runs `go install github.com/suzuki-shunsuke/pinact/v5/cmd/pinact@v5.0.2`, then runs `pinact run --fix=false --no-api -e '^greeterhq/greeter-acceptance/'`, in that order
- Maps to: `spec/security_ci_spec.rb`

### Requirement: Dependabot opens update PRs for bundler and GitHub Actions
`.github/dependabot.yml` SHALL configure the `bundler` and `github-actions`
ecosystems so Dependabot opens update pull requests for both, weekly, with minor
and patch updates grouped and the label `dependencies`.

#### Scenario: Both ecosystems update weekly
- **WHEN** `.github/dependabot.yml` is parsed
- **THEN** it is `version: 2` and has exactly the ecosystems `bundler` and `github-actions`, each for directory `/` with `schedule.interval` `weekly`
- Maps to: `spec/dependabot_config_spec.rb`

#### Scenario: Minor and patch updates are grouped and labelled
- **WHEN** `.github/dependabot.yml` is parsed
- **THEN** each ecosystem has a group whose `update-types` are exactly `minor` and `patch`, and the label `dependencies`
- Maps to: `spec/dependabot_config_spec.rb`

### Requirement: The gem declares zero runtime dependencies
`greeter-core.gemspec` SHALL declare no runtime dependencies. Tooling such as
bundler-audit SHALL be a development dependency of the `Gemfile` only.

#### Scenario: Gemspec has no runtime dependencies
- **WHEN** `Gem::Specification.load('greeter-core.gemspec')` is loaded
- **THEN** its `runtime_dependencies` are empty
- Maps to: `spec/gemspec_spec.rb`

#### Scenario: The scanner is a development-only dependency
- **WHEN** the `Gemfile` and the gemspec are read
- **THEN** `bundler-audit` is in the Gemfile's `development` group and is not a dependency of the gemspec
- Maps to: `spec/gemspec_spec.rb`
