# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # Which of the notes that were heard are the tune. FoundTune knows where an instrument has it, and
      # here it also counts how loud they were, and what another recording of the song holds. A piano lets every
      # note fade, but in another arrangement strings or winds often have the tune, and hold it.
      #
      # In 24 songs with piano that a computer played twice, as they are and with the voice on strings or winds, the F1
      # of the tune went from 0.68 to 0.75.
      class Melody
        extend T::Sig

        # What it is worth to be louder than most, for each standard deviation. A second recording of
        # the same song has the same tune most often this way.
        LOUD = 2.0

        # The same for being held in the other recording. It costs as much again for each that another note which starts
        # with it is held more.
        HELD = 3.0

        # What an octave above the middle is worth where the other recording has a say.
        OCTAVE_UP = 1.8

        # What each note is worth less then. It is known better which are the tune, so fewer have to be taken for it.
        CHOOSY = 1.0

        # A tune hardly goes higher than this D, and each semitone above it costs so much. What doubles it an octave
        # higher often does. In those 24 songs no tune gets there.
        HIGHEST = 86
        TOO_HIGH = 1.0

        # In ticks: the least that a note lasts.
        SHORTEST = 6

        T::Sig::WithoutRuntime.sig do
          params(notes: T::Array[Struck], grid: Timing::Grid, second: T.nilable(Checking::Second))
            .returns(T::Array[Struck])
        end
        def self.in(notes, grid:, second: nil)
          sorted = notes.sort_by { |note| [grid.tick_of(note.at), note.pitch] }
          spans = spans_of(sorted, grid:)
          loud = Common::Statistics.standard(sorted.map { |note| note.onset + note.loudness })
          worth = second ? worth_with(second, sorted, spans:, grid:) : Voices::FoundTune.worth(spans)
          bonus = loud.zip(worth, spans).map { |one, more, span|
            LOUD * one + more.to_f - TOO_HIGH * [T.must(span).last - HIGHEST, 0].max
          }
          measures = Songs::Measure.count(grid.meters, finish: grid.finish)
          Voices::Refrain.new(spans, measures:, bonus:).places.map { |index| T.must(sorted[index]) }
        end

        # The notes on the grid. Two that start together keep their order.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Struck], grid: Timing::Grid).returns(T::Array[Span]) }
        def self.spans_of(notes, grid:)
          notes.map do |note|
            start = grid.tick_of(note.at)
            [start, [grid.tick_of(note.stop), start + SHORTEST].max, note.pitch]
          end
        end

        # What each note is worth for where it lies and how it is held.
        T::Sig::WithoutRuntime.sig do
          params(second: Checking::Second, notes: T::Array[Struck], spans: T::Array[Span], grid: Timing::Grid)
            .returns(T::Array[Float])
        end
        def self.worth_with(second, notes, spans:, grid:)
          held = Common::Statistics.standard(notes.map { |note| second.held(note.pitch, from: grid.time_of(note.at)) })
          most = spans.zip(held).group_by { |span, _| span.first }.transform_values { |same|
            same.map { |_, much| much.to_f }.max.to_f
          }
          places = Voices::FoundTune.worth(spans, octave_up: OCTAVE_UP)
          spans.zip(held, places).map do |span, much, place|
            place.to_f - CHOOSY + HELD * (2 * much.to_f - most.fetch(span.first))
          end
        end

        private_class_method :spans_of, :worth_with
      end
    end
  end
end
