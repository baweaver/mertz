# typed: false
# frozen_string_literal: true

Encoding.default_external = Encoding::UTF_8

# Has to start before Mertz is loaded.
if ENV["COVERAGE"]
  require "simplecov"

  SimpleCov.start do
    add_filter("/spec/")
    minimum_coverage(95)
  end
end

require "json"
require "tmpdir"
require "mertz"
require "mertz/cli"

Dir[File.join(__dir__, "support", "*.rb")].each { |file| require file }

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand(config.seed)

  config.include(ScoreHelpers)
  config.include(TabHelpers)
  config.include(ProgramHelpers)
end
