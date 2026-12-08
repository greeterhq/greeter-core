# frozen_string_literal: true

require 'open3'
require 'yaml'

# Structural checks on .github/workflows/ci.yml for dependency scanning and
# action pinning (add-dependency-scanning). Nothing here touches the network.
RSpec.describe 'CI security workflow' do
  let(:root) { File.expand_path('..', __dir__) }
  let(:workflow) { YAML.safe_load_file(File.join(root, '.github', 'workflows', 'ci.yml')) }
  let(:jobs) { workflow.fetch('jobs') }

  def security_entry
    jobs.find { |_key, job| job['name'] == 'Security Test' }
  end

  def security_job
    expect(security_entry).not_to be_nil, 'ci.yml has no job named "Security Test"'
    security_entry ? security_entry.last : {}
  end

  def runs(job)
    job.fetch('steps', []).filter_map { |step| step['run']&.gsub(/\s+/, ' ')&.strip }
  end

  def in_order?(indexes)
    indexes.none?(&:nil?) && indexes.each_cons(2).all? { |first, second| first <= second }
  end

  it 'runs the audit after bundle install, with no bypass, and does not wait for lint',
     :aggregate_failures,
     requirement: 'ci-fails-on-a-known-advisory',
     scenario: 'security-test-job-audits-the-installed-lockfile' do
    job = security_job
    commands = runs(job)
    install = commands.index { |command| command.match?(/\Abundle install\b/) }
    audit = commands.index { |command| command.include?('bundle exec bundle-audit check --update') }

    expect(in_order?([install, audit])).to be(true)
    expect(job['permissions']).to eq('contents' => 'read')
    expect(job).not_to have_key('needs')
    expect(job).not_to have_key('continue-on-error')
    expect(job.fetch('steps', []).any? { |step| step.key?('continue-on-error') }).to be(false)
    expect(job.fetch('steps', []).any? { |step| step.dig('with', 'bundler-cache') }).to be(false)
    expect(commands.join("\n")).not_to include('--ignore')
    expect(commands.join("\n")).not_to include('${{')
  end

  it 'makes publish wait for the Security Test job as well as functional and performance',
     :aggregate_failures,
     requirement: 'ci-fails-on-a-known-advisory',
     scenario: 'publish-waits-for-the-security-test-job' do
    security_key = security_entry&.first
    expect(security_key).not_to be_nil, 'ci.yml has no job named "Security Test"'

    expect(Array(jobs.dig('publish', 'needs'))).to include('functional', 'performance', security_key)
  end

  it 'pins every action in .github/workflows to a commit SHA with a tag comment',
     :aggregate_failures,
     requirement: 'every-action-is-pinned-to-a-commit-sha',
     scenario: 'workflows-in-this-repo-pin-every-action' do
    files = Dir.glob('.github/workflows/*.yml', base: root).sort
    output, status = Open3.capture2e('ruby', File.join(root, 'bin', 'check-action-pins'), *files, chdir: root)

    expect(files).not_to be_empty
    expect(output).to be_empty
    expect(status.success?).to be(true)
  end

  it 'installs pinact after setup-go and runs it with the tag-only lint flags in the lint job',
     :aggregate_failures,
     requirement: 'every-action-is-pinned-to-a-commit-sha',
     scenario: 'lint-job-installs-and-runs-pinact' do
    steps = jobs.fetch('lint').fetch('steps')
    setup_go = steps.index { |step| step['uses'].to_s.start_with?('actions/setup-go@') }
    install = steps.index do |step|
      step['run'].to_s.include?('go install github.com/suzuki-shunsuke/pinact/v5/cmd/pinact@v5.0.2')
    end
    lint = steps.index do |step|
      step['run'].to_s.gsub(/\s+/, ' ').include?("pinact run --fix=false --no-api -e '^greeterhq/greeter-acceptance/'")
    end

    expect(in_order?([setup_go, install, lint])).to be(true)
  end
end
