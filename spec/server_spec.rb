# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'tmpdir'

# Runs server.rb as a separate process, from a copy so no local .env is read.
RSpec.describe 'server.rb' do
  let(:warning) { 'Certificate verification is off' }

  # Stdin is empty, so the server exits as soon as it's ready.
  def start_server(verify_ssl)
    Dir.mktmpdir do |dir|
      root = File.expand_path('..', __dir__)
      FileUtils.cp_r([File.join(root, 'server.rb'), File.join(root, 'lib')], dir)
      env = { 'PIHOLE_URL' => 'https://127.0.0.1:1', 'PIHOLE_PASSWORD' => '', 'PIHOLE_VERIFY_SSL' => verify_ssl }
      Open3.capture3(env, RbConfig.ruby, File.join(dir, 'server.rb'), stdin_data: '')
    end
  end

  it 'warns on stderr, not stdout, when verification is off' do
    stdout, stderr, = start_server('false')

    expect(stderr).to include(warning)
    expect(stdout).to be_empty
  end

  [nil, 'true', 'FALSE', ''].each do |value|
    it "leaves verification on when PIHOLE_VERIFY_SSL is #{value.inspect}" do
      _, stderr, status = start_server(value)

      expect(status).to be_success
      expect(stderr).not_to include(warning)
    end
  end
end
