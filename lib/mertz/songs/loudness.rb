# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # How loud it is at any moment, between the dynamics that are printed too: a hairpin, or a word such as cresc., leads
    # from one to the next step by step.
    class Loudness
      extend T::Sig

      # Where a gradual change starts or stops, by the names of MusicXML: crescendo, diminuendo or stop.
      Hairpin = T.type_alias { [Integer, String] }

      WAYS = T.let({"crescendo" => 1, "diminuendo" => -1}.freeze, T::Hash[String, Integer])
      STOP = "stop"

      # From soft to loud.
      NAMES = T.let(Dynamics::USUAL.keys.freeze, T::Array[String])

      # With nothing printed.
      UNMARKED = T.let(T.must(NAMES.index("mf")), Integer)

      LOUDER = /\bcresc/i
      SOFTER = /\b(dim|decresc|smorz|morendo|perdendo|calando)/i

      # The most measures that a word goes on for. In 202 scores half of them reach the next mark within two measures,
      # and three in four within three.
      LONGEST_WORD = 4

      # The part of a measure in which a dynamic after a hairpin still belongs to it.
      NEAR = 2

      # A gradual change. from and goal are places among NAMES, or between them.
      class Swell < T::Struct
        extend T::Sig

        const :start, Integer
        const :stop, Integer
        const :way, Integer
        const :from, Float, default: 0.0
        const :goal, Float, default: 0.0

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def include?(tick) = tick >= start && tick < stop

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
        def at(tick) = from + (goal - from) * (tick - start).fdiv(stop - start)
      end

      T::Sig::WithoutRuntime.sig do
        params(
          dynamics: T::Array[Dynamics::Change],
          measures: T::Array[Measure],
          hairpins: T::Array[Hairpin],
          words: T::Array[[Integer, String]]
        )
          .void
      end
      def initialize(dynamics, measures:, hairpins: [], words: [])
        @dynamics = T.let(dynamics.sort_by(&:first), T::Array[Dynamics::Change])
        @measures = measures
        @finish = T.let(T.must(measures.last).stop, Integer)
        @hairpins = T.let(self.class.paired(hairpins, finish: @finish), T::Array[Swell])
        @words = words
        @swells = T.let([], T::Array[Swell])
        cut.each { |swell| @swells << led(swell) }
      end

      # Each hairpin from its start to its stop. One ends where the next one starts, or with the music.
      T::Sig::WithoutRuntime.sig { params(hairpins: T::Array[Hairpin], finish: Integer).returns(T::Array[Swell]) }
      def self.paired(hairpins, finish:)
        hairpins.each_with_index.filter_map do |(start, name), index|
          way = WAYS[name] or next
          stop = [hairpins[index + 1]&.first || finish, finish].min
          Swell.new(start:, stop:, way:) if stop > start
        end
      end

      # A place among NAMES: 4 is mf, and 4.5 is halfway from there to f.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
      def at(tick) = @swells.find { |swell| swell.include?(tick) }&.at(tick) || settled(tick)

      private

      # Where nothing changes: what was printed last, or what the last gradual change led to.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
      def settled(tick)
        last = @swells.reverse_each.find { |swell| swell.stop <= tick }
        marked = @dynamics.reverse_each.find { |at, _| at <= tick }&.first
        last && (marked.nil? || marked < last.stop) ? last.goal : printed(tick)
      end

      # What the last printed dynamic says.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
      def printed(tick) = level(@dynamics.reverse_each.find { |at, _| at <= tick })

      T::Sig::WithoutRuntime.sig { params(change: T.nilable(Dynamics::Change)).returns(Float) }
      def level(change) = ((change && NAMES.index(change.last)) || UNMARKED).to_f

      # Every gradual change, from one printed dynamic to the next.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Swell]) }
      def cut
        [*@hairpins, *said].sort_by(&:start).flat_map do |swell|
          marks = @dynamics.map(&:first).select { |tick| tick > swell.start && tick < swell.stop }
          [swell.start, *marks, swell.stop].each_cons(2).map { |start, stop|
            swell.with(start: T.must(start), stop: T.must(stop))
          }
        end
      end

      # Those that are written as a word.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Swell]) }
      def said
        ways = @words.filter_map { |tick, said| [tick, way_of(said)] if way_of(said) }
        ends = [*@dynamics, *ways].map(&:first) + @hairpins.flat_map { |swell| [swell.start, swell.stop] }
        alone = ways.reject { |start, _| @hairpins.any? { |swell| swell.include?(start) } }
        alone.map { |start, way| Swell.new(start:, stop: over(start, ends:), way: T.must(way)) }
      end

      # A word lasts until something else is printed.
      T::Sig::WithoutRuntime.sig { params(start: Integer, ends: T::Array[Integer]).returns(Integer) }
      def over(start, ends:)
        index = @measures.index { |measure| measure.include?(start) } || @measures.size - 1
        longest = T.must(@measures[index, LONGEST_WORD]&.last).stop
        T.must([*ends.select { |tick| tick > start }, longest].min)
      end

      T::Sig::WithoutRuntime.sig { params(said: String).returns(T.nilable(Integer)) }
      def way_of(said)
        return -1 if said.match?(SOFTER)

        1 if said.match?(LOUDER)
      end

      # With where it comes from and where it leads. Two crescendos in a row each start from the printed dynamic, so
      # that a page full of them doesn't end at fff.
      T::Sig::WithoutRuntime.sig { params(swell: Swell).returns(Swell) }
      def led(swell)
        now, base = settled(swell.start), printed(swell.start)
        from = swell.way.positive? ? [now, base].min : [now, base].max
        target = target_of(swell)
        goal = target && (target - from) * swell.way > 0 ? target : from + swell.way
        swell.with(from:, goal: goal.clamp(0.0, (NAMES.size - 1).to_f))
      end

      # The dynamic that is printed where it ends, or just after.
      T::Sig::WithoutRuntime.sig { params(swell: Swell).returns(T.nilable(Float)) }
      def target_of(swell)
        near = swell.stop + Measure.at(@measures, tick: swell.start).length / NEAR
        found = @dynamics.find { |tick, _| tick >= swell.stop && tick <= near }
        level(found) if found
      end
    end
  end
end
