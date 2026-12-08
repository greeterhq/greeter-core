## Context

greeter-core has no runtime dependencies and `lib/` is untouched, so there is
no public API change (no before/after API to show). The changes are CI, repo
configuration and specs. Today every action in `ci.yml` is referenced by tag,
nothing scans gems, and nothing updates gems or actions. `adopt-live-docs`
(archived) left action pinning to this change (its S9).

## Decisions

### Audited lockfile
`Gemfile.lock` is gitignored because greeter-core is a gem: consumers resolve
their own versions. The `Security Test` job therefore audits the lockfile that
`bundle install` creates in CI, which is the latest resolution of the Gemfile
plus the gemspec. It does not audit a developer's local lockfile or any
consumer's lockfile (each app scans its own). Because the gem has no runtime
dependencies, the audit covers development and test tooling only. The existing
weekly `schedule` trigger also runs it, so a new advisory surfaces within a
week even when nothing is pushed.

The job does not use `bundler-cache`: it runs an explicit `bundle install` so
the lockfile is resolved fresh on every run and cannot be a stale cached one.

### Security Test job
```yaml
security:
  name: Security Test
  runs-on: ubuntu-latest
  permissions:
    contents: read
  steps:
    - uses: actions/checkout@<sha> # <tag>
      with:
        persist-credentials: false
    - uses: ruby/setup-ruby@<sha> # <tag>
      with:
        ruby-version: ${{ env.RUBY_VERSION }}
        bundler: ${{ env.BUNDLER_VERSION }}
    - name: Install gems
      run: bundle install
    - name: Audit gems for known advisories
      run: bundle exec bundle-audit check --update
```
It has no `needs` (decided: it does not wait for `lint`), so it runs in parallel
with `lint` and reports even when lint fails. `bundle-audit check` prints
`Name:`, `Version:` and `CVE:` / `GHSA:` for each finding and exits 1, which is
the failure the requirement asks for; there is no `--ignore`, no
`.bundler-audit.yml`, no `continue-on-error`, and no `|| true`, so an advisory
or a failed database update fails the job.

`publish` becomes `needs: [functional, performance, security]` (decided): a
release does not go out with a known advisory in the audited lockfile. Because
the job fetches the advisory database, an unreachable GitHub then also blocks a
tag release until the run is repeated; that is accepted (D4).

### Gemfile
`gem 'bundler-audit', require: false` joins the existing
`group :development, :test`. The gemspec is not touched.

### Advisory fixture
`spec/advisory_scan_spec.rb` runs
`bundle exec bundle-audit check spec/fixtures/advisory --gemfile-lock Gemfile.lock --database spec/fixtures/advisory/db`
(no `--update`, so no network: bundler-audit 0.9.3 downloads only when the
database directory is missing or empty, and pulls only with `--update`; the
example also asserts the directory exists and the output has no "Download" or
"Updating"). The database is `spec/fixtures/advisory/db/gems/rack/CVE-2019-16782.yml`,
downloaded once with `curl -fsSL` from
`rubysec/ruby-advisory-db` (master) and kept unchanged, in the
`gems/<gem>/<ID>.yml` layout bundler-audit reads. A directory that is not a git
clone is accepted (bundler-audit only runs git when `.git` exists).

The fixture lockfile `spec/fixtures/advisory/Gemfile.lock` pins **rack 2.0.7**
and nothing else. Reason: the entry lists `patched_versions: ["~> 1.6.12",
">= 2.0.8"]` and no `unaffected_versions`. 2.0.7 is excluded by both listed
patched ranges (not in the `~> 1.6.12` series, and below `2.0.8`), and no
unaffected range covers it, so bundler-audit reports the advisory. 2.0.7 is the
last 2.0.x release before the fix. The expected output is `Name: rack`,
`Version: 2.0.7` and `CVE: CVE-2019-16782`; exit status 1. Both the name
`Gemfile.lock` and a `.gitignore` exception
(`!/spec/fixtures/advisory/Gemfile.lock`) are needed because the repository
ignores `Gemfile.lock` everywhere. The fixture is frozen: it proves bundler-audit
fails and names things, not that the live database still lists this CVE.

### Pin rule and `bin/check-action-pins`
CI enforces pinning with pinact (as requested). RSpec cannot call pinact
without installing Go in the functional job, so the specs use
`bin/check-action-pins`, a stdlib Ruby script (frozen string literal, executable,
not packaged: the gemspec file list is `lib/` only). It scans each given file
line by line for `uses:` and applies:
- `./local` actions and `docker://` references are not checked;
- a ref matching `^greeterhq/greeter-acceptance/` is accepted only when the
  version is `vX.Y.Z` (this closes the gap that pinact's `-e` exclusion would
  let `@main` through);
- every other ref must be `owner/repo[/path]@<40 hex>` followed on the same line
  by a comment containing an exact `vX.Y.Z` tag.
It prints `FILE:LINE: ACTION: <reason>` per problem and exits 1, else 0. Limit:
it cannot check offline that the comment tag really resolves to the SHA; pinact
(`--no-api` also skips this) and Dependabot own that. This duplicates part of
pinact on purpose, so the rule is tested offline (decided: the stdlib script
stays the default; running pinact in RSpec would need Go and pinact in the
functional job).

### Lint job
In `lint`, after checkout: `actions/setup-go`, then
`go install github.com/suzuki-shunsuke/pinact/v5/cmd/pinact@v5.0.2`, then
`pinact run --fix=false --no-api -e '^greeterhq/greeter-acceptance/'`. `go-version`
is `stable` (decided). PATH is settled without relying on `setup-go`: the install
step appends `$(go env GOPATH)/bin` to `$GITHUB_PATH`, and pinact runs in the next
step. Original note: whether `$(go env GOPATH)/bin` is on `PATH` after
`setup-go` is checked at apply time; if not, the step calls the binary by path.

### Dependabot
```yaml
version: 2
updates:
  - package-ecosystem: bundler
    directory: "/"
    schedule: {interval: weekly}
    labels: [dependencies]
    groups:
      minor-and-patch:
        update-types: [minor, patch]
  - package-ecosystem: github-actions
    directory: "/"
    schedule: {interval: weekly}
    labels: [dependencies]
    groups:
      minor-and-patch:
        update-types: [minor, patch]
```
Major updates open one PR each. For `github-actions`, Dependabot reads the
`# vX.Y.Z` comment and rewrites SHA and comment together, which keeps pins
current. For `bundler`, with no committed lockfile Dependabot can only update
version constraints written in the Gemfile and gemspec (for example
`rspec ~> 3.13`); unconstrained gems are not bumped because they have nothing to
bump, and are covered by the audit instead. The label `dependencies` must exist
in the repository, or Dependabot skips it with a warning (maintainer check).

### Suite tags
Reusable workflows from `greeterhq/greeter-acceptance` stay on a `vX.Y.Z` suite
tag instead of a SHA. That is acceptable because greeter-acceptance has an
active tag ruleset `suite-tags` (id 26911026, target `tag`, include
`refs/tags/v*`, rules `creation`, `update`, `deletion`, `non_fast_forward`),
confirmed by the owner with `gh api repos/greeterhq/greeter-acceptance/rulesets`:
a published `v*` tag cannot be moved, updated or deleted, so the tag behaves like
a fixed reference. greeter-core uses no such workflow today.

### Pinning is the owner's step
New steps in `ci.yml` (`setup-go`, the security job) are written by tag, and the
owner then runs `pinact run` (with API access) over `.github/workflows/`, which
replaces every tag by SHA plus tag comment. Until then the "Workflows in this
repo pin every action" example is red and the lint step fails; that is the
intended order in tasks.md. The implementation does not hand-write SHAs.

### Specs and tags
Slugs are the heading text lowercased with each run of other characters
replaced by one `-`.

| Spec file | Requirement slug | Scenario slug |
|---|---|---|
| `spec/advisory_scan_spec.rb` | ci-fails-on-a-known-advisory | advisory-in-the-lockfile-fails-and-is-named |
| `spec/security_ci_spec.rb` | ci-fails-on-a-known-advisory | security-test-job-audits-the-installed-lockfile |
| `spec/security_ci_spec.rb` | same | publish-waits-for-the-security-test-job |
| `spec/bin/check_action_pins_spec.rb` | every-action-is-pinned-to-a-commit-sha | tag-only-action-fails-the-pin-check |
| `spec/bin/check_action_pins_spec.rb` | same | sha-without-an-exact-tag-comment-fails-the-pin-check |
| `spec/bin/check_action_pins_spec.rb` | same | acceptance-reusable-workflows-stay-on-a-suite-tag |
| `spec/security_ci_spec.rb` | same | workflows-in-this-repo-pin-every-action |
| `spec/security_ci_spec.rb` | same | lint-job-installs-and-runs-pinact |
| `spec/dependabot_config_spec.rb` | dependabot-opens-update-prs-for-bundler-and-github-actions | both-ecosystems-update-weekly |
| `spec/dependabot_config_spec.rb` | same | minor-and-patch-updates-are-grouped-and-labelled |
| `spec/gemspec_spec.rb` | the-gem-declares-zero-runtime-dependencies | gemspec-has-no-runtime-dependencies |
| `spec/gemspec_spec.rb` | same | the-scanner-is-a-development-only-dependency |

Fixtures are `spec/fixtures/advisory/**` and `spec/fixtures/action_pins/*.yml`
(none end in `_spec.rb`, so the suite never loads them). The pin-check examples
run the script as a subprocess, as `repo_trace_merge_spec` does. The trace-check
(`adopt-live-docs`) already reads in-flight deltas, so these tags are required
now. `spec/support/slug_spec.rb` gets one hand-written row per new heading (16
rows, in its `repo_headings` table), so the suite stays green once the headings
are in `openspec/specs/`; this is an edit to an existing spec and is done with
the guard open.

### RuboCop
The new tooling specs are added to the existing, commented exclusions in
`.rubocop.yml` (`RSpec/DescribeClass`, `RSpec/ExampleLength`, and
`RSpec/MultipleMemoizedHelpers` where needed). No other cop is relaxed.

## Security considerations

Reviewed against `.kiro/steering/security-review.md`. The OWASP API Top 10,
input reflection, error leakage and log-injection items concern a handler;
greeter-core has none (no I/O, `lib/` unchanged), so they do not apply here.
The Wave 1 additions that apply are covered below. The synthetic-traffic header
does not apply (no traffic to a deployed stage), and no telemetry is added.

| # | Finding | Severity | Resolution |
|---|---|---|---|
| D1 | Dependency confusion: the Gemfile has a single `source 'https://rubygems.org'`, so a same-named gem from another source cannot win. The new `bundler-audit` is a well-known gem name, and a typo-squat would run in CI with install-time code. | Low | Exact name `bundler-audit` from the single source; Dependabot reviews its updates. `greeter-core` itself is published and owned on rubygems.org by trusted publishing. No new source is added. |
| D2 | Unpinned actions: a moved tag runs new code in CI. This includes `actions/create-github-app-token`, which holds the greeter-docs dispatch private key (S9 of `adopt-live-docs`). | Medium | Every action is pinned to a 40-character SHA with the tag in a comment; lint fails on tag-only references; Dependabot `github-actions` keeps pins current. Closes S9. |
| D3 | The pinact `-e '^greeterhq/greeter-acceptance/'` exclusion lets any ref of those reusable workflows through, including a branch such as `@main`. A moved branch would run new code with the caller's secrets. | Medium | `bin/check-action-pins` (run by RSpec on the real workflows) accepts that prefix only at `vX.Y.Z`. greeter-core uses none today. Residual: a tag could be moved, which greeter-acceptance blocks with an active tag ruleset (see "Suite tags" below). |
| D4 | `bundle-audit check --update` downloads ruby-advisory-db from GitHub over HTTPS, unauthenticated and unsigned. A tampered or unreachable database could hide an advisory or fail the run. | Low, accepted | The job fails when the update fails (no `|| true`), so it fails closed. A compromised database could only cause a false negative, and the job holds no secrets. |
| D5 | The lockfile is not committed, so the audit covers the latest resolution only, not any consumer's or developer's lockfile. With zero runtime dependencies the gem adds nothing to a consumer's lockfile. | Low, accepted | Stated above. Consumers scan their own lockfiles. |
| D6 | Installing pinact with `go install ...@v5.0.2` fetches a tag. The Go module proxy and checksum database fix the content once first seen, but a tag cannot be pinned to a SHA in the form requested. | Low, accepted | Version fixed to `v5.0.2` as requested; the binary runs with `--no-api` (no token), in a job with `contents: read` and no secrets. |
| D7 | Workflow injection: the new steps use no untrusted `${{ }}` in `run:`. The security job runs on pull requests, including from forks, and receives no secrets. | Low | Job permissions are `contents: read`; the "Security Test job audits the installed lockfile" example asserts no `${{` in `run:` and no `continue-on-error`. Top-level `permissions: {contents: read}` already applies. |
| D8 | Grouped Dependabot PRs hold several updates in one review. There is no auto-merge. | Low | Groups cover minor and patch only; majors come separately; every PR runs the full CI, including the audit and the pin lint, before merge. |
| D9 | A failing advisory cannot be silenced by config: there is no `--ignore` or `.bundler-audit.yml`. A real exception would need a reviewed change. | None | The CI-structure example asserts no `--ignore` in the job. |
| D10 | Tokens and secrets: none added. The Dependabot PR runs get a read-only token and no repository secrets; `trace` and `notify-docs` stay gated to `main` and `schedule`. | None | No change. |

No secret is written to the repo, logs or artifacts. bundle-audit output holds
gem names, versions and advisory ids only.

## Risks / trade-offs
- Until the owner runs pinact, the lint step and the "pin every action"
  example are red by design.
- `bundle-audit --update` makes CI depend on GitHub being reachable; a
  transient failure needs a re-run.
- A fixture advisory can drift from the real database; it only proves that
  bundler-audit fails and names things, not that the live database is current.
- The Ruby pin script duplicates part of pinact (accepted).
- `publish` now depends on a network fetch of the advisory database (D4).

## Assumptions
- Job key `security`, display name exactly `Security Test`.
- Pinact is run by the owner with network access after the workflow edits.

## Decisions on the open questions
1. Pin check in RSpec: the stdlib `bin/check-action-pins` stays the default.
2. Advisory fixture: the real ruby-advisory-db entry
   `gems/rack/CVE-2019-16782.yml`, with rack pinned to 2.0.7 (see "Advisory
   fixture").
3. Publish gate: yes. `publish` needs `security` as well as `functional` and
   `performance`, with its own scenario.
4. `actions/setup-go` `go-version`: `stable`.
5. Tag protection: confirmed on greeter-acceptance (see "Suite tags").
6. Security Test does not wait for `lint`.

## Verification

Evidence recorded at archive, after PR #8 was merged to main.

- **Pinning (2.7).** The owner ran `pinact run -e '^greeterhq/greeter-acceptance/'`,
  which pinned 20 references. `pinact run --check` exited 0, and
  `bin/check-action-pins .github/workflows/*.yml` exited 0 with no output.
- **Suite (3.1).** `bundle exec rspec`: 86 examples, 0 failures, and no `lib/`
  diff. Two existing examples in `spec/ci_workflow_spec.rb` found the token step
  by `actions/create-github-app-token@v3`. After pinning, that string no longer
  matches, so the owner changed them to match on
  `actions/create-github-app-token@`. The owner made this edit, not the agent.
- **Lint and audit (3.2, 3.3).** RuboCop reports no offenses.
  `bundle exec bundle-audit check --update` printed "No vulnerabilities found".
- **Dependabot (3.5).** The repository's Dependabot page
  (`github.com/greeterhq/greeter-core/network/updates`) lists two version-update
  entries, "Gemfile" (bundler) and ".github/workflows/ci.yml" (github-actions),
  each with a "Recent update jobs" link, so both ecosystems in
  `.github/dependabot.yml` are registered. The Dependencies tab says "Dependency
  graph is disabled". Version updates do not need the graph. Enabling it, which
  Dependabot alerts need, is a follow-up outside this change.

## Follow-up
- Enable the dependency graph so Dependabot alerts work (outside this change).
- Other greeterHQ repos get the same job, Dependabot file and pin lint.
