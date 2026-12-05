# frozen_string_literal: true

require_relative "lib/daidai/version"

Gem::Specification.new do |spec|
  spec.name = "daidai"
  spec.version = Daidai::VERSION
  spec.authors = [ "davafons" ]
  spec.summary = "Pure-Ruby Japanese conjugation and deinflection"
  spec.description = "Daidai is a table-driven, pure-Ruby port of jconj's conjugation " \
                     "algorithm, built on the JMdictDB conjugation tables. It conjugates " \
                     "Japanese verbs and adjectives from a dictionary-form word and its " \
                     "JMdict part-of-speech code, and deinflects inflected forms with " \
                     "Yomitan's rules, with no dependencies, no native extension and " \
                     "nothing to download at runtime."
  spec.homepage = "https://github.com/davafons/daidai"
  spec.license = "GPL-3.0-only"
  spec.required_ruby_version = ">= 3.2"

  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir[
    "lib/**/*.rb",
    "lib/daidai/resources/*.csv",
    "lib/daidai/resources/*.json",
    "CHANGELOG.md",
    "LICENSE",
    "NOTICE",
    "README.md"
  ]
  spec.require_paths = [ "lib" ]

  spec.add_development_dependency "minitest", "~> 5.0"
  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rubocop", "~> 1.0"
end
