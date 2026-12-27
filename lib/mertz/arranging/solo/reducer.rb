# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # A song or an instrumental with a clear tune, for one guitar.
    module Solo
      # Keeps the whole tune over a bass that rings, with as much between them as the hand
      # has room for.
      class Reducer
        extend T::Sig

        # How many notes to put between, and what they are worth to the solver, from the
        # fullest to the barest.
        FULLNESS = T.let(
          [[3, 1.0], [3, 0.5], [2, 0.5], [3, 0.25], [2, 0.25], [2, 0.2], [1, 0.2]].freeze,
          T::Array[[Integer, Float]]
        )

        # The same for a song that was already made for a guitar, and so has nothing in it to spare. What is
        # between counts for as much as the bass, and then for less.
        WHOLE = T.let([[3, 3.0], [3, 2.0], [3, 1.5], *FULLNESS].freeze, T::Array[[Integer, Float]])

        # Take the first that is no harder than this.
        PLAYABLE = 6.5

        # Semitones above the lowest string that a tune needs to be an octave lower.
        ROOM = 12

        # What a point of difficulty is worth, in percent of the notes.
        EASE = 2.5

        # Keys with open strings to spare, as the pitch class of their home note.
        HOMES = T.let([4, 9, 2, 7, 0].freeze, T::Array[Integer])
        TUNINGS = T.let(%w[standard drop-d].freeze, T::Array[String])

        # What counts when choosing a key: the percent of the notes that stay, the percent on open strings,
        # how hard it is, whether its home note is an open bass string, and whether it can stay in the key it
        # was written in. In 37 pieces that people arranged for guitar, theirs is among the first three of all
        # twelve keys 65 times in 100 by this. By the notes that stay and the ease of it alone it was 27.
        KEPT = 0.5
        OPEN = 1.0
        HANDS = 1.0
        OPEN_HOME = 10.0
        STAYS = 15.0
        BASS_STRINGS = 3

        # most is how hard it may be, for a song that was already made for a guitar.
        sig {
          params(song: Songs::Midi::Song, title: String, tune: Symbol, pickup: Float, most: T.nilable(Float)).void
        }
        def initialize(song, title:, tune: :top, pickup: 0.0, most: nil)
          @fullness = T.let(most ? WHOLE : FULLNESS, T::Array[[Integer, Float]])
          @most = T.let(most || PLAYABLE, Float)
          @piece = T.let(Piece.of(song, title:, tune:, pickup:), Piece)
          # A line that nobody sings stays high, though it is easier an octave lower.
          @high = T.let(tune == :line, T::Boolean)
        end

        # The fullest that can be played, an octave lower if that is easier. tuning and
        # transpose may be auto.
        sig { params(tuning: String, transpose: T.any(Integer, String)).returns(Tabs::Tab) }
        def call(tuning: Converter::AUTO, transpose: Converter::AUTO)
          tuning, shift = setting(tuning:, transpose:)
          lowest = T.must(Guitar::Fretboard.parse_tuning(tuning).first)
          usual = Attempt.new(@piece, tuning:, shift:)
          low = usual.lower
          tabs = [usual, *(low if low.lowest_sung >= lowest + ROOM && !@high)].map { |attempt| fullest(attempt) }
          most = tabs.map { |tab| notes_in(tab) }.max
          T.must(tabs.max_by { |tab| 100.0 * notes_in(tab) / T.must(most) - EASE * tab.grade.strain })
        end

        # For two guitars, in the key and tuning that suit one.
        sig { params(tuning: String, transpose: T.any(Integer, String)).returns([Tabs::Tab, Tabs::Tab]) }
        def duet(tuning: Converter::AUTO, transpose: Converter::AUTO)
          tuning, shift = setting(tuning:, transpose:)
          Duet.new(Attempt.new(@piece, tuning:, shift:)).call
        end

        # The tuning and the key that keep the most, with the least effort.
        sig { params(tuning: String, transpose: T.any(Integer, String)).returns([String, Integer]) }
        def setting(tuning: Converter::AUTO, transpose: Converter::AUTO)
          tunings = tuning == Converter::AUTO ? TUNINGS : [tuning]
          shifts = transpose.is_a?(Integer) ? [transpose] : HOMES.map { |home| shift_to(home) }
          settings = tunings.product(shifts)
          return T.must(settings.first) if settings.one?

          T.must(settings.max_by { |name, shift| worth(tuning: name, shift:) })
        end

        private

        sig { params(tab: Tabs::Tab).returns(Integer) }
        def notes_in(tab) = tab.steps.sum { |step| step.shape.pitches.size }

        sig { params(attempt: Attempt).returns(Tabs::Tab) }
        def fullest(attempt)
          tabs = T.let([], T::Array[Tabs::Tab])
          @fullness.each do |most, worth|
            tab = attempt.tab(most:, worth:)
            return tab if tab.grade.strain <= @most

            tabs << tab
          end

          T.must(tabs.min_by { |tab| tab.grade.strain })
        end

        # The shortest way from the song's home note to another.
        sig { params(home: Integer).returns(Integer) }
        def shift_to(home) = (home - @piece.song.home + OCTAVE / 2) % OCTAVE - OCTAVE / 2

        sig { params(tuning: String, shift: Integer).returns(Float) }
        def worth(tuning:, shift:)
          tab = Attempt.new(@piece, tuning:, shift:).tab(most: 3, worth: 0.5)
          kept = notes_in(tab)
          open = tab.steps.sum { |step| step.shape.pitches.size - step.shape.frets.size }
          KEPT *
            100 *
            kept /
            tab.note_count +
            OPEN *
            100 *
            open /
            kept -
            HANDS *
            tab.grade.strain +
            (open_home?(tuning:, shift:) ? OPEN_HOME : 0.0) +
            (shift.zero? ? STAYS : 0.0)
        end

        # Whether the home note is an open bass string.
        sig { params(tuning: String, shift: Integer).returns(T::Boolean) }
        def open_home?(tuning:, shift:)
          basses = Guitar::Fretboard.parse_tuning(tuning).first(BASS_STRINGS)
          basses.any? { |string| ((string - @piece.song.home - shift) % OCTAVE).zero? }
        end
      end
    end
  end
end
