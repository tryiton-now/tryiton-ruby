# frozen_string_literal: true

require_relative "lib/tryiton/version"

Gem::Specification.new do |spec|
  spec.name          = "tryiton"
  spec.version       = Tryiton::VERSION
  spec.authors       = ["TryItOn"]
  spec.summary       = "Official Ruby SDK for the TryItOn AI virtual try-on API: clothing, accessories, hairstyles, tattoos and live webcam try-on."
  spec.description    = "Add photoreal AI virtual try-on to your Ruby or Rails app: clothing, accessories, eyewear, jewelry, " \
                       "hairstyles and tattoos from one photo, plus live webcam try-on sessions for a virtual fitting room."
  spec.homepage      = "https://docs.tryiton.now"
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 2.6"

  spec.files         = Dir.chdir(__dir__) { Dir["lib/**/*.rb", "sig/**/*.rbs", "README.md", "CHANGELOG.md", "LICENSE"] }
  spec.require_paths = ["lib"]

  spec.metadata = {
    "homepage_uri" => "https://tryiton.now",
    "documentation_uri" => "https://docs.tryiton.now",
    "source_code_uri" => "https://github.com/tryiton-now/tryiton-ruby",
    "bug_tracker_uri" => "https://github.com/tryiton-now/tryiton-ruby/issues",
    "changelog_uri" => "https://github.com/tryiton-now/tryiton-ruby/blob/main/CHANGELOG.md",
  }
end
