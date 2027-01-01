# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # Says where the tempo starts to change. A file only has the numbers, often many small steps of them, and whoever
    # reads the tab has to know that it gets faster before it does.
    class TempoWords
      extend T::Sig

      Change = T.type_alias { Tempos::Change }

      # From start to stop the tempo goes one way.
      class Run < T::Struct
        const :start, Integer
        const :stop, Integer
        const :from, Float
        const :to, Float
        const :gradual, T::Boolean
      end

      # From here on nobody misses a change. Smaller ones happen by themselves.
      HEARD = T.let(Tempos::SUDDEN, Float)

      # Steps further apart than this aren't one change.
      TOGETHER = T.let(3 * BAR, Integer)

      # What is shorter is a note that is held, and no tempo.
      SHORTEST = BEAT

      # With a change in every second measure or more the tempo is what somebody played, and no instruction.
      PLAYED = 0.5

      # What a score says about its tempo itself.
      SAID = /accel|string|rit|rall|allarg|tempo|mosso|calando|smorz|morendo|affret|slow|fast/i

      # song is what the tempos are from. Where it has words of its own about them, those are enough.
      T::Sig::WithoutRuntime.sig { params(song: Midi::Song).void }
      def initialize(song)
        @song = song
        @tempos = T.let(kept(song.tempos), T::Array[Change])
      end

      # The tick of each change and what to say there.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Integer, String]]) }
      def call
        return [] if @tempos.size < 2 || played?

        usual = T.let(opening, Float)
        said = runs.filter_map do |run|
          word = word_for(run, usual:)
          # What it comes back to is the tempo before the last change.
          usual = [A_TEMPO, FIRST].include?(word) ? run.to : run.from
          [run.start, word] if word
        end

        said.reject { |tick, _| said?(tick) }
      end

      A_TEMPO = "a tempo"
      FIRST = "Tempo I"
      private_constant(:A_TEMPO, :FIRST)

      private

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def opening = T.must(@tempos.first).last

      # Without what is over at once, unless it is all there is.
      T::Sig::WithoutRuntime.sig { params(tempos: T::Array[Change]).returns(T::Array[Change]) }
      def kept(tempos)
        tempos
          .each_with_index
          .reject { |(tick, _), index|
            following = tempos[index + 1]
            index.positive? && following && following.first - tick < SHORTEST && back?(tempos, index:)
          }
          .map(&:first)
      end

      # Whether the tempo goes back at once to what it was.
      T::Sig::WithoutRuntime.sig { params(tempos: T::Array[Change], index: Integer).returns(T::Boolean) }
      def back?(tempos, index:)
        ratio(tempos.fetch(index - 1).last, tempos.fetch(index + 1).last) < HEARD
      end

      # Whether somebody played the file, with a tempo of its own for each beat or so.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def played? = @tempos.size >= PLAYED * @song.measures.size

      # Changes in one direction, one soon after the other.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Run]) }
      def runs
        pairs = Common::Neighbors.in(@tempos).reject { |one, other| one.last == other.last }
        together = pairs.slice_when { |(from, at), (_, following)|
          turned = (at.last > from.last) != (following.last > at.last)
          turned || following.first - at.first > TOGETHER
        }
        together.map do |steps|
          (before, first), (_, last) = steps.fetch(0), steps.fetch(-1)
          Run.new(
            start: first.first.round,
            stop: last.first.round,
            from: before.last,
            to: last.last,
            gradual: steps.size > 1
          )
        end
      end

      T::Sig::WithoutRuntime.sig { params(one: Float, other: Float).returns(Float) }
      def ratio(one, other) = [one, other].max.fdiv([one, other].min)

      # A single step is a new tempo if that stays, and a gradual change if it is soon over.
      T::Sig::WithoutRuntime.sig { params(run: Run, usual: Float).returns(T.nilable(String)) }
      def word_for(run, usual:)
        from, to = run.from, run.to
        return if ratio(from, to) < HEARD
        return A_TEMPO if ratio(from, usual) >= HEARD && ratio(to, usual) < HEARD
        return FIRST if ratio(to, opening) < HEARD
        return to > from ? "accel." : "rit." if run.gradual || !stays?(run.stop)

        to > from ? "più mosso" : "meno mosso"
      end

      # Whether the tempo is the same for some measures from a tick on.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
      def stays?(tick)
        over = @tempos.find { |at, _| at > tick }&.first || T.must(@song.measures.last).stop
        over - tick >= TOGETHER
      end

      # Whether the score says something about the tempo within a measure of it.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
      def said?(tick) = @song.words.any? { |at, words| (at - tick).abs <= BAR && words.match?(SAID) }
    end
  end
end
