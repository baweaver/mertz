# typed: strict
# frozen_string_literal: true

require "yaml"

module Mertz
  module Judging
    # What others found out about music that somebody wrote, as numbers. Each has the name that it goes
    # by and says whose it is. A higher number is always more like written music.
    #
    # They look at the same thing from several sides, since any one of them can be fooled: how much a
    # piece comes back, how well it can be packed, whether its rhythm grooves, and how clear its keys
    # and chords are. Musicality weighs them by how well each tells written music from the rest.
    module Heuristics
      extend T::Sig

      DATA = T.let(File.expand_path("../../../data/heuristics.yml", __dir__), String)

      # What a question is called, who came up with it and where to read about it.
      class Credit < T::Struct
        extend T::Sig

        const :name, String
        const :by, String
        const :url, T.nilable(String)

        T::Sig::WithoutRuntime.sig { returns(String) }
        def to_s = "#{name} (#{by})"
      end

      # For every question of Musicality.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Credit]) }
      def self.credits
        @credits ||= T.let(
          YAML
            .load_file(DATA, symbolize_names: true)
            .transform_values { |one| Credit.new(name: one.fetch(:name), by: one.fetch(:by), url: one[:url]) },
          T.nilable(T::Hash[Symbol, Credit])
        )
      end

      # The answers of all of them. Without two whole measures there is nothing to compare.
      T::Sig::WithoutRuntime.sig { params(moments: Oddities::Moments).returns(T::Hash[Symbol, Float]) }
      def self.answers(moments)
        bars = Bars.new(moments)
        return {} if bars.size < 2

        repeats = SelfSimilarity.new(bars)
        {
          **repeats.answers,
          **Motifs.new(bars).answers,
          **Compression.new(bars).answers,
          **Groove.new(bars).answers,
          **Harmonies.new(bars).answers,
          **Proportions.new(bars).answers,
          **Expectation.new(bars).answers,
          **Scales.new(bars).answers
        }
      end
    end
  end
end

require_relative "heuristics/bars"
require_relative "heuristics/self_similarity"
require_relative "heuristics/motifs"
require_relative "heuristics/compression"
require_relative "heuristics/groove"
require_relative "heuristics/harmonies"
require_relative "heuristics/proportions"
require_relative "heuristics/expectation"
require_relative "heuristics/scales"
