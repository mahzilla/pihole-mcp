# frozen_string_literal: true

require 'rspec/core/rake_task'
require 'rubocop/rake_task'

RSpec::Core::RakeTask.new(:spec)
RuboCop::RakeTask.new(:lint)

desc 'Check Gemfile.lock for gems with known vulnerabilities'
task :audit do
  sh 'bundle exec bundle-audit check --update'
end

task default: %i[lint spec]
