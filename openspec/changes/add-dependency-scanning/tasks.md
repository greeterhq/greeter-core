## 1. Red tests

The owner runs `tests-open` before this group and `tests-close` after it. The agent runs neither. Group 1 is the only group that edits `spec/`. Commit as `test(add-dependency-scanning): ...` with the failing output.

- [x] 1.1 Write `spec/gemspec_spec.rb` (runtime dependencies empty; `bundler-audit` in the Gemfile's `development` group and not in the gemspec), tagged per design.md; show red: the second example fails because `bundler-audit` is not in the Gemfile, the first passes today and guards the rule
- [x] 1.2 Write `spec/dependabot_config_spec.rb` and show red because `.github/dependabot.yml` does not exist (an expectation failure on the missing file, not a syntax error)
- [x] 1.3 Write `spec/bin/check_action_pins_spec.rb` and fixtures `spec/fixtures/action_pins/*.yml` (tag-only; SHA without tag comment; short SHA; acceptance at `@v1.2.3`, `@main` and a SHA), running `bin/check-action-pins` as a subprocess; show red because the script does not exist
- [x] 1.4 Write `spec/advisory_scan_spec.rb` and the fixtures `spec/fixtures/advisory/Gemfile.lock` (rack 2.0.7) and `spec/fixtures/advisory/db/gems/rack/CVE-2019-16782.yml` (downloaded once, unchanged), plus the `.gitignore` exception for the fixture lockfile; no network; show red because `bundle-audit` is not in the bundle
- [x] 1.5 Write `spec/security_ci_spec.rb` (Security Test job structure with no `needs`, no `${{` in `run:`, no `--ignore`, no `continue-on-error`; publish needs the Security Test job; lint job order setup-go, go install, pinact; real workflows pass the pin check); show red because the job and steps do not exist
- [x] 1.6 Add the 16 hand-written rows (heading to slug) for the new requirement and scenario headings to `repo_headings` in `spec/support/slug_spec.rb`, and verify `bundle exec rspec spec/support/slug_spec.rb` is still green
- [x] 1.7 Add the new spec files to the existing commented exclusions in `.rubocop.yml` (not under `spec/`) and verify `bundle exec rubocop` is clean
- [x] 1.8 Run `bundle exec rspec` and confirm the failures are exactly the red examples above (86 examples, 11 failures: every new example except the gemspec runtime-dependency guard), then the owner runs `tests-close`

## 2. Implementation

Guard closed. No edits under `spec/`. Do not hand-write SHAs and do not run pinact; the owner does that in 2.7.

- [x] 2.1 `Gemfile`: add `gem 'bundler-audit', require: false` to the `:development, :test` group; run `bundle install` and verify `bundle exec bundle-audit version` prints a version and `spec/gemspec_spec.rb` is green
- [x] 2.2 `bin/check-action-pins` (stdlib only, executable, frozen string literal, rules in design.md); verify `bundle exec rspec spec/bin/check_action_pins_spec.rb` is green and `bundle exec rubocop` is clean for the script
- [x] 2.3 `.github/dependabot.yml` as in design.md; verify `spec/dependabot_config_spec.rb` is green
- [x] 2.4 `ci.yml`: add the `security` job (name `Security Test`) with `permissions: {contents: read}`, no `needs`, checkout with `persist-credentials: false`, setup-ruby without `bundler-cache`, `bundle install`, then `bundle exec bundle-audit check --update`; verify its "audits the installed lockfile" example in `spec/security_ci_spec.rb` and `spec/advisory_scan_spec.rb` are green
- [x] 2.5 `ci.yml`: change `publish` to `needs: [functional, performance, security]`; verify the "Publish waits for the Security Test job" example is green
- [x] 2.6 `ci.yml`: add to `lint`, after checkout, `actions/setup-go` (`go-version: stable`), `go install github.com/suzuki-shunsuke/pinact/v5/cmd/pinact@v5.0.2` and `pinact run --fix=false --no-api -e '^greeterhq/greeter-acceptance/'`, written with tag references; verify the "Lint job installs and runs pinact" example is green and that the PATH question in design.md is settled
- [ ] 2.7 Owner step: run `pinact run` (with API access) over `.github/workflows/`, review the diff, and confirm every `uses:` is a 40-character SHA with a `# vX.Y.Z` comment; verify `ruby bin/check-action-pins .github/workflows/*.yml` exits 0 and the "Workflows in this repo pin every action" example is green
- [x] 2.8 `.talismanrc`: refresh checksums for edited tracked files that already have an entry (`.github/workflows/ci.yml`, `.rubocop.yml`, `README.md`); verify `talisman --githook pre-commit` reports nothing. Note: it only scans staged changes, so with nothing staged it proves little, and the `ci.yml` checksum goes stale again when the owner runs pinact in 2.7, so recompute it then
- [x] 2.9 README: a short note on the Security Test job, Dependabot, and the pinning rule (`pinact run` to pin, `vX.Y.Z` for greeter-acceptance reusable workflows); verify the commands in it run as written

## 3. Verify and docs

- [ ] 3.1 `bundle exec rspec` is green (the trace-check confirms every new requirement and scenario has a tagged example); no `lib/` diff (`git diff main --stat -- lib` is empty); no CHANGELOG entry (`lib/` unchanged)
- [ ] 3.2 `bundle exec rubocop` is clean
- [ ] 3.3 `bundle exec bundle-audit check --update` run locally against the local lockfile reports no advisories, or each finding is shown to the owner
- [ ] 3.4 `openspec validate add-dependency-scanning --strict --no-interactive` passes; after archive, `openspec validate --all --strict --no-interactive` passes with a written Purpose in the main spec
- [ ] 3.5 Owner confirms in the repository settings, after merge, that Dependabot version updates are enabled
- [x] 3.7 The `dependencies` label exists on greeter-core: created by the owner
- [x] 3.6 Tag protection on greeter-acceptance suite tags: confirmed by the owner (ruleset `suite-tags`, target `tag`, `refs/tags/v*`, active; rules `creation`, `update`, `deletion`, `non_fast_forward`); recorded in design.md under "Suite tags"

## Workflow follow-up

- Archive after review; the delta has a `## Purpose`, so the main spec needs no placeholder.
