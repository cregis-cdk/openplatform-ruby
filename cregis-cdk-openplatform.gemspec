# frozen_string_literal: true

require_relative 'lib/cregis_cdk_openplatform/version'

Gem::Specification.new do |spec|
  spec.name = 'cregis-cdk-openplatform'
  spec.version = CregisCdk::OpenPlatform::VERSION
  spec.authors = ['Cregis']
  spec.email = ['support@cregis.com']

  spec.summary = 'Official Ruby SDK for the Cregis Custody OpenPlatform API'
  spec.description = 'Official Ruby SDK for the Cregis Custody OpenPlatform API: request signing, ' \
                     'HTTP client, error mapping, callback verification and all third-party business endpoints.'
  spec.homepage = 'https://github.com/cregis-cdk/openplatform-ruby'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 2.6'

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir['lib/**/*.rb', 'README.md', 'LICENSE', 'Rakefile'].select { |file| File.file?(file) }
  end
  spec.require_paths = ['lib']

  spec.metadata = {
    'homepage_uri' => spec.homepage,
    'source_code_uri' => spec.homepage,
    'bug_tracker_uri' => "#{spec.homepage}/issues",
    'changelog_uri' => "#{spec.homepage}/blob/main/README.md",
    'rubygems_mfa_required' => 'true'
  }
end
