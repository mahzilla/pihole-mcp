# frozen_string_literal: true

require 'rake/testtask'
require 'rubocop/rake_task'

Rake::TestTask.new(:test) do |t|
  t.libs << 'test'
  t.pattern = 'test/**/*_test.rb'
  t.warning = false
end

RuboCop::RakeTask.new(:lint)

desc 'Check Gemfile.lock for gems with known vulnerabilities'
task :audit do
  sh 'bundle exec bundle-audit check --update'
end

task default: %i[lint test]
