# frozen_string_literal: true

require 'bundler'

# The gem ships with zero runtime dependencies; tooling such as bundler-audit
# belongs to the Gemfile's development group only (add-dependency-scanning).
RSpec.describe 'greeter-core.gemspec' do
  let(:root) { File.expand_path('..', __dir__) }
  let(:gemspec) { Gem::Specification.load(File.join(root, 'greeter-core.gemspec')) }

  it 'declares no runtime dependencies',
     requirement: 'the-gem-declares-zero-runtime-dependencies',
     scenario: 'gemspec-has-no-runtime-dependencies' do
    expect(gemspec.runtime_dependencies).to be_empty
  end

  it 'keeps bundler-audit in the Gemfile development group and out of the gemspec',
     :aggregate_failures,
     requirement: 'the-gem-declares-zero-runtime-dependencies',
     scenario: 'the-scanner-is-a-development-only-dependency' do
    scanner = Bundler.definition.dependencies.find { |dependency| dependency.name == 'bundler-audit' }

    expect(scanner).not_to be_nil, 'Gemfile does not declare bundler-audit'
    expect(scanner&.groups).to include(:development)
    expect(gemspec.dependencies.map(&:name)).not_to include('bundler-audit')
  end
end
