# frozen_string_literal: true

require "bundler/gem_tasks"
require "rspec/core/rake_task"

RSpec::Core::RakeTask.new(:spec)

desc("Check the types with Sorbet")
task(:types) { sh("srb", "tc") }

desc("Check the formatting with rubyfmt")
task(:format) { sh("rubyfmt", "--check", "lib", "spec", "corpus", "exe") }

desc("Check that no method is too long or has too many branches")
task(:quality) { sh("rubocop") }

# Without the corpus, which runs the same code again on seventeen pieces.
desc("Fail if the specs for single classes leave too much of the code unused")
task(:coverage) { sh({"COVERAGE" => "1", "RUBYOPT" => "--yjit"}, "rspec", "spec/mertz") }

desc("Measure the corpus and compare it with corpus/baseline.json")
task(:corpus) { ruby "--yjit", "corpus/measure.rb" }

desc("Measure the corpus and save the result as the new baseline")
task("corpus:accept") { ruby "--yjit", "corpus/measure.rb", "--accept" }

desc("Plant mistakes in the corpus and count the ones that --odd finds")
task(:oddities) { ruby "--yjit", "corpus/oddities.rb" }

desc("Write a text tab, PDF and MP3 of every piece in the corpus")
task("corpus:export") { ruby "--yjit", "corpus/export.rb" }

# Tasks for work that isn't part of the gem, such as private transcriptions.
Dir["tmp/tasks/*.rake"].each { |tasks| import(tasks) }

task(default: %i[types quality spec])
