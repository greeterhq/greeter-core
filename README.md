# greeter-core

[![CI](https://github.com/greeterhq/greeter-core/actions/workflows/ci.yml/badge.svg)](https://github.com/greeterhq/greeter-core/actions/workflows/ci.yml)

Pure domain core and ports for the Greeter application.

## Quick start

Install the gem from rubygems.org, then start an `irb` session that greets
Alice Bonsu. The gem is pure domain logic with no I/O, so the session drives it
with the bundled `FixedClock` test double — no adapter required. `GreetingService`
accepts any `clock:` that responds to `#now`; a real app injects its own.

```bash
gem install greeter-core

irb -r greeter/core -r greeter/core/testing <<'RUBY'
clock    = Greeter::Core::Testing::FixedClock.new
service  = Greeter::Core::Domain::GreetingService.new(clock: clock)
greeting = service.greet('alice bonsu')
puts greeting.guest_name.display   # prints: Alice Bonsu
RUBY
```

## Install locally and try it in irb

Build the gem from the gemspec and install the resulting `.gem` into your local
RubyGems, then explore it in an `irb` session. This gem is pure domain + ports
with no I/O, so the `irb` walkthrough drives it with the bundled `FixedClock`
test double — no adapter required.

### 1. Build and install from source

```bash
# from the greeter-core root
gem build greeter-core.gemspec        # => greeter-core-<version>.gem
gem install ./greeter-core-*.gem      # installs into your local RubyGems
```

### 2. Use it in an irb session

Start `irb` with the library required (the gem is not auto-loaded into a plain
`irb`):

```bash
irb -r greeter/core -r greeter/core/testing
```

Then, in the session:

```ruby
# A clock is injected; the testing double returns a fixed time (no Time.now).
clock   = Greeter::Core::Testing::FixedClock.new
service = Greeter::Core::Domain::GreetingService.new(clock: clock)

greeting = service.greet('alice bonsu')
greeting.guest_name.display   # => "Alice Bonsu"
greeting.greeted_at           # => 2024-06-01 09:00:00 UTC

# Names are validated; invalid input raises InvalidGuestName.
service.greet('')             # => raises Greeter::Core::Domain::InvalidGuestName
```

If you prefer not to pass `-r` flags, start a bare `irb` and require the files
from inside the session instead:

```ruby
require 'greeter/core'
require 'greeter/core/testing'
```

### Uninstall

```bash
gem uninstall greeter-core
```

## Install, verify, commit
### from greeter-core root
`bundle install`

### domain + ports + testing specs
`bundle exec rspec`

### lint
`bundle exec rubocop`

### smoke-test the packaged load path resolves and behaves
```bash
bundle exec ruby -Ilib -e "require 'greeter/core'; puts Greeter::Core::Domain::GuestName.new('alice bonsu').display" # prints: Alice Bonsu
```

### confirm the gem builds cleanly
```bash
gem build greeter-core.gemspec
```

### latency benchmark
`bundle exec rspec spec/benchmarks --pattern 'spec/benchmarks/**/*_bench.rb'`


## Live docs: requirement traceability

greeter-docs shows which OpenSpec requirements this gem has and whether the
tests that verify them passed.

- Every RSpec example that verifies a requirement is tagged
  `requirement: '<slug>', scenario: '<slug>'`. The slug is the heading text
  after `### Requirement:` or `#### Scenario:`, lowercased, with each run of
  characters other than a-z and 0-9 replaced by `-`, and `-` trimmed.
- `spec/trace_check_spec.rb` fails when a requirement has no tagged example or
  a tag matches no requirement. Requirements added or modified by an in-flight
  change under `openspec/changes/` count too.
- `RepoTraceFormatter` (`spec/support/repo_trace_formatter.rb`) writes a
  `greeterhq.repo-trace.v1` file with slugs, statuses, locations and run
  metadata only, never example descriptions:
  ```bash
  REPO_TRACE_PATH=tmp/repo-trace.json bundle exec rspec --format RepoTraceFormatter
  ```
- In CI, `functional` and `performance` each write a partial trace. On push to
  `main` and every Monday at 06:17 UTC, the `trace` job merges them with
  `bin/merge-repo-trace` and uploads the `repo-trace` artifact (kept 90 days),
  then `notify-docs` sends `docs-refresh` to greeter-docs. This needs the
  `DISPATCH_APP_CLIENT_ID` variable, the `DISPATCH_APP_PRIVATE_KEY` secret, and
  the `greeterhq-dispatch` app installed on greeter-docs.

## Dependency scanning and action pinning

- The `Security Test` job in CI runs `bundle install`, then
  `bundle exec bundle-audit check --update`, and fails on any advisory,
  naming the gem and the advisory. `Gemfile.lock` is gitignored (this is a
  gem), so it audits the lockfile that `bundle install` creates in CI. It also
  runs weekly, and `publish` waits for it. Run it locally with
  `bundle exec bundle-audit check --update`.
- `.github/dependabot.yml` opens weekly update PRs for `bundler` and
  `github-actions`, with minor and patch updates grouped and the label
  `dependencies`.
- Every action in `.github/workflows/` is pinned to a full 40-character commit
  SHA with the exact tag in a comment. To pin new or changed actions, run
  `pinact run`. The `lint` job fails when an action is referenced by tag only
  (`pinact run --fix=false --no-api -e '^greeterhq/greeter-acceptance/'`).
  Reusable workflows from `greeterhq/greeter-acceptance` are excluded and stay
  on a `vX.Y.Z` suite tag. Check the pins offline with
  `ruby bin/check-action-pins .github/workflows/*.yml`.
- The gem declares no runtime dependencies; `bundler-audit` is a development
  dependency of the `Gemfile` only.


## Publishing to RubyGems.org

The `publish` job in `.github/workflows/ci.yml` publishes the gem to
[rubygems.org](https://rubygems.org). It runs **only when a version tag is
pushed** (a tag matching `v*`, e.g. `v0.1.0`) and **only after** the `lint`,
`functional`, and `performance` jobs pass.

Publishing uses RubyGems **trusted publishing** (OIDC): GitHub Actions proves its
identity to RubyGems and receives a short-lived, single-use API key at run time.
No long-lived RubyGems API key is stored in GitHub.

### 1. Create the RubyGems account (one time)

- Sign up / sign in at <https://rubygems.org>.
- Enable MFA on the account (RubyGems requires it for publishing).

### 2. Configure trusted publishing on RubyGems (one time)

The gem is already registered on rubygems.org
(<https://rubygems.org/gems/greeter-core>). Open the gem page → **Trusted
publishers** → **Create**, and add a GitHub Actions publisher matching this repo
and workflow:

| Field | Value |
| --- | --- |
| Repository owner | `greeterhq` |
| Repository name | `greeter-core` |
| Workflow filename | `ci.yml` |
| Environment | `rubygems` |

The **Environment** must match the `environment: rubygems` set on the `publish`
job in the workflow.

### 3. Create the matching GitHub environment (one time)

In the GitHub repo: **Settings → Environments → New environment**, name it
`rubygems`. No secrets are needed — trusted publishing supplies the credential.
Optionally add a **deployment protection rule** (e.g. required reviewer, or
restrict to tags matching `v*`) so releases require approval.

There are **no repository secrets to add** for publishing.

### 4. Release a new version

1. Bump `VERSION` in `lib/greeter/core/version.rb` (the workflow fails if the tag
   and gem version disagree).
2. Commit and push to your default branch.
3. Tag and push the tag:

   ```bash
   git tag v0.1.0
   git push origin v0.1.0
   ```

The `publish` job runs after the lint/functional/performance gate and publishes
`greeter-core-<version>` to rubygems.org via trusted publishing.

### Consuming the published gem

Because it's public on rubygems.org, no special configuration is needed:

```ruby
# Gemfile
gem "greeter-core"
```

```bash
gem install greeter-core
```
