# frozen_string_literal: true

require_relative "lib/mertz/version"

Gem::Specification.new do |spec|
  spec.name = "mertz"
  spec.version = Mertz::VERSION
  spec.authors = ["Brandon Weaver"]

  spec.summary = "Guitar tab from any music"
  spec.description = "Makes classical guitar tab, with fingerings, from MIDI files, MusicXML scores and recordings, and " \
                     "arranges piano music for guitar. Also finds chords and keys, and voices and connects chords."
  spec.homepage = "https://github.com/baweaver/mertz"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 4.0"

  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(__dir__) { Dir["lib/**/*.rb", "data/*.{json,yml}", "exe/*", "docs/*.md", "licenses/*.txt", "README.md", "CHANGELOG.md", "LICENSE.txt"] }
  spec.bindir = "exe"
  spec.executables = ["mertz"]
  spec.require_paths = ["lib"]

  spec.add_dependency "midilib", "~> 4.0"
  spec.add_dependency "prawn", "~> 2.5"
  spec.add_dependency "rexml", "~> 3.2"
  spec.add_dependency "rubyzip", "~> 3.0"
  spec.add_dependency "sorbet-runtime", "~> 0.5"
  spec.add_dependency "wavefile", "~> 1.1"
end
