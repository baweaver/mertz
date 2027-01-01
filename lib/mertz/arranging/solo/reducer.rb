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

        # Keys with open strings to spare, as the pitch class of their home note. The key it was written in is tried too.
        HOMES = T.let([4, 9, 2, 7, 0].freeze, T::Array[Integer])

        # What counts when choosing a key: the percent of the notes that stay, the percent on open strings,
        # how hard it is, whether its home note is an open bass string, and whether it can stay in the key it
        # was written in. In 37 pieces that people arranged for guitar, theirs is among the first three of all
        # twelve keys 65 times in 100 by this. By the notes that stay and the ease of it alone it was 27.
        KEPT = 0.5
        OPEN = 1.0

        # Open strings beyond this share add nothing. A key with more of them holds the hand down by the nut, and the tune
        # with it. Half of those people have between 21 and 27 in 100.
        ENOUGH_OPEN = 25.0

        # What each semitone counts that the tune lies higher, wherever the key and its octave put it together. With this
        # and ENOUGH_OPEN the key that people chose is among the first three for 29 of the 37 pieces, and was for 25.
        HIGHER = 0.5

        HANDS = 1.0
        OPEN_HOME = 10.0
        STAYS = 15.0

        # The same for the basses that measures begin with: the percent of them on open strings, and of those that the
        # key puts below the lowest string, so that they have to go up. With both, the key that people chose for 37
        # piano pieces is among the first three 70 times in 100, where it was 62, and the tuning is theirs 72 times,
        # where it was 62.
        OPEN_BASS = 0.2
        TOO_LOW = 0.3

        # Where the top line of 325 guitar pieces lies in the middle, or a little lower, as a mean pitch, and what each
        # semitone below that costs. A key that suits the basses can push the tune down among them.
        MIDDLE = 61
        SUNK = 4.5

        # What each fret costs that a tune goes past the fifteenth, where no hand likes to be.
        PAST_FIFTEENTH = 1.0

        # What an ABRSM grade counts when it looks for an easier key for a singer. The tune is whole in every key then, and
        # keys that are nearly as good otherwise can be a grade apart. Of 2 to 10, this did best in 25 songs with piano,
        # and in 25 others it did as well as there.
        EASIER = 6.0

        # A tune only goes further down than this for an easier key, in semitones, if it would be harder than the grade that
        # most players of these tabs are at home in. Bright songs lose more by it than a grade.
        SINKS = 6
        HARD_GRADE = 7.0

        # In a hurry it only tries so many keys and tunings, those that look best before anything is fingered. In 38
        # of 40 pieces the best one was among them, and in the others one that was nearly as good.
        LIKELIEST = 6

        # most is how hard it may be, for a song that was already made for a guitar. quick finds the key in a third of
        # the time.
        T::Sig::WithoutRuntime.sig do
          params(song: Songs::Midi::Song, title: String, tune: Symbol, most: T.nilable(Float), quick: T::Boolean).void
        end
        def initialize(song, title:, tune: :top, most: nil, quick: false)
          @quick = quick
          @fullness = T.let(most ? WHOLE : FULLNESS, T::Array[[Integer, Float]])
          @most = T.let(most || PLAYABLE, Float)
          @piece = T.let(Piece.of(song, title:, tune:), Piece)
          # A line that nobody sings stays high, though it is easier an octave lower.
          @high = T.let(tune == :line, T::Boolean)
          @sung = T.let(tune == :voice, T::Boolean)
          @worths = T.let({}, T::Hash[[String, Integer], [Float, Float]])
        end

        # The fullest that can be played, an octave lower if that is easier. tuning and
        # transpose may be auto.
        T::Sig::WithoutRuntime.sig { params(tuning: String, transpose: T.any(Integer, String)).returns(Tabs::Tab) }
        def call(tuning: Converter::AUTO, transpose: Converter::AUTO)
          best = setting(tuning:, transpose:)
          tab, other = [best, easier(than: best)].compact.map { |name, shift| made(tuning: name, shift:) }
          other && better?(other, than: T.must(tab)) ? other : T.must(tab)
        end

        # For two guitars, in the key and tuning that suit one.
        T::Sig::WithoutRuntime.sig {
          params(tuning: String, transpose: T.any(Integer, String)).returns([Tabs::Tab, Tabs::Tab])
        }
        def duet(tuning: Converter::AUTO, transpose: Converter::AUTO)
          tuning, shift = setting(tuning:, transpose:)
          Duet.new(Attempt.new(@piece, tuning:, shift:)).call
        end

        # The tuning and the key that keep the most, with the least effort.
        T::Sig::WithoutRuntime.sig {
          params(tuning: String, transpose: T.any(Integer, String)).returns([String, Integer])
        }
        def setting(tuning: Converter::AUTO, transpose: Converter::AUTO)
          @worths.clear
          tunings = tuning == Converter::AUTO ? Guitar::USUAL_TUNINGS : [tuning]
          shifts = transpose.is_a?(Integer) ? [transpose] : HOMES.map { |home| shift_to(home) } | [0]
          settings = tunings.product(shifts)
          return T.must(settings.first) if settings.one?

          settings = settings.max_by(LIKELIEST) { |name, shift| promise(tuning: name, shift:) } if @quick
          T.must(settings.max_by { |name, shift| worth(tuning: name, shift:) })
        end

        private

        T::Sig::WithoutRuntime.sig { params(tuning: String, shift: Integer).returns(Tabs::Tab) }
        def made(tuning:, shift:)
          lowest = T.must(Guitar::Fretboard.parse_tuning(tuning).first)
          usual = Attempt.new(@piece, tuning:, shift:)
          low = usual.lower
          tabs = [usual, *(low if low.lowest_sung >= lowest + ROOM && !@high)].map { |attempt| fullest(attempt) }
          most = tabs.map { |tab| notes_in(tab) }.max
          T.must(tabs.max_by { |tab| 100.0 * notes_in(tab) / T.must(most) - EASE * tab.grade.strain })
        end

        # Another tuning and key for a singer, if there is one that is about as good and may be easier. Nil if not.
        T::Sig::WithoutRuntime.sig { params(than: [String, Integer]).returns(T.nilable([String, Integer])) }
        def easier(than:)
          return unless @sung && @worths.size > 1

          found, = @worths.max_by { |_, (worth, grade)| worth - EASIER * grade }
          found unless found == than
        end

        # Whether another key is easier, and leaves the tune about where it was or is worth the loss.
        T::Sig::WithoutRuntime.sig { params(other: Tabs::Tab, than: Tabs::Tab).returns(T::Boolean) }
        def better?(other, than:)
          grade = Grading::Abrsm.estimate(than)
          return false if Grading::Abrsm.estimate(other) >= grade

          grade > HARD_GRADE || height_in(than) - height_in(other) <= SINKS
        end

        # How high the tune lies in a tab, as a mean pitch.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
        def height_in(tab)
          pitches = tab.markings.lead.values
          pitches.sum.fdiv([pitches.size, 1].max)
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Integer) }
        def notes_in(tab) = tab.steps.sum { |step| step.shape.pitches.size }

        T::Sig::WithoutRuntime.sig { params(attempt: Attempt).returns(Tabs::Tab) }
        def fullest(attempt)
          tabs = T.let([], T::Array[[Tabs::Tab, Integer, Float]])
          @fullness.each do |most, worth|
            tab = attempt.tab(most:, worth:)
            return attempt.even(tab, most:, worth:) if tab.grade.strain <= @most

            tabs << [tab, most, worth]
          end

          tab, most, worth = T.must(tabs.min_by { |tab, _, _| tab.grade.strain })
          attempt.even(tab, most:, worth:)
        end

        # The shortest way from the song's home note to another.
        T::Sig::WithoutRuntime.sig { params(home: Integer).returns(Integer) }
        def shift_to(home) = (home - @piece.song.home + OCTAVE / 2) % OCTAVE - OCTAVE / 2

        T::Sig::WithoutRuntime.sig { params(tuning: String, shift: Integer).returns(Float) }
        def worth(tuning:, shift:)
          attempt = Attempt.new(@piece, tuning:, shift:)
          tab = attempt.tab(most: 3, worth: 0.5, beam: @quick ? Converter::TRIAL_BEAM : Guitar::Solver::BEAM)
          kept = notes_in(tab)
          open = tab.steps.sum { |step| step.shape.pitches.size - step.shape.frets.size }
          likes = [
            KEPT * 100 * kept / tab.note_count,
            open_worth(100.0 * open / kept),
            -HANDS * tab.grade.strain,
            bass_worth(tab, tuning:, shift:),
            tune_worth(attempt),
            key_worth(tuning:, shift:)
          ]
          likes.sum.tap { |sum| @worths[[tuning, shift]] = [sum, Grading::Abrsm.estimate(tab)] if @sung }
        end

        # What can be said for a key and a tuning before anything is fingered.
        T::Sig::WithoutRuntime.sig { params(tuning: String, shift: Integer).returns(Float) }
        def promise(tuning:, shift:)
          low = basses.empty? ? 0.0 : 100.0 * low_basses(tuning:, shift:) / basses.size
          tune_worth(Attempt.new(@piece, tuning:, shift:)) + key_worth(tuning:, shift:) - TOO_LOW * low
        end

        T::Sig::WithoutRuntime.sig { params(tuning: String, shift: Integer).returns(Float) }
        def key_worth(tuning:, shift:) = (open_home?(tuning:, shift:) ? OPEN_HOME : 0.0) + (shift.zero? ? STAYS : 0.0)

        # How many basses have to go up, because they are below the lowest string.
        T::Sig::WithoutRuntime.sig { params(tuning: String, shift: Integer).returns(Integer) }
        def low_basses(tuning:, shift:)
          lowest = T.must(Guitar::Fretboard.parse_tuning(tuning).first)
          basses.count { |_, pitch| pitch + shift < lowest }
        end

        # What a share of open strings is worth, in percent.
        T::Sig::WithoutRuntime.sig { params(share: Float).returns(Float) }
        def open_worth(share) = OPEN * [share, ENOUGH_OPEN].min

        # What it's worth where the tune lies.
        T::Sig::WithoutRuntime.sig { params(attempt: Attempt).returns(Float) }
        def tune_worth(attempt)
          sunk = [middle - attempt.height, 0].max
          HIGHER * attempt.height - SUNK * sunk - PAST_FIFTEENTH * [attempt.highest_sung - Octaves::HIGH_TOP, 0].max
        end

        # Where the tune belongs, as a mean pitch. A bright one belongs higher.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def middle = MIDDLE + Octaves.lift(@piece.voices.tune)

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, tuning: String, shift: Integer).returns(Float) }
        def bass_worth(tab, tuning:, shift:)
          return 0.0 if basses.empty?

          steps = tab.steps.to_h { |step| [step.tick, step] }
          open = basses.count { |start, pitch| open_bass?(steps[start], pitch: pitch + shift) }
          low = low_basses(tuning:, shift:)
          100 * (OPEN_BASS * open - TOO_LOW * low) / basses.size
        end

        # Whether a note is the lowest there, in any octave, and costs no finger.
        T::Sig::WithoutRuntime.sig { params(step: T.nilable(Guitar::Step), pitch: Integer).returns(T::Boolean) }
        def open_bass?(step, pitch:)
          low, _, fret = step&.shape&.places&.min
          !low.nil? && fret == 0 && ((low - pitch) % OCTAVE).zero?
        end

        # Where measures begin => the bass there, as it was written.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
        def basses
          @basses ||= T.let(
            begin
              starts = @piece.measures.to_set(&:start)
              struck = @piece.played.select { |note| starts.include?(note.start) && note.pitch < Support::BASS_BELOW }
              struck.group_by(&:start).transform_values { |notes| bass_of(notes.map(&:pitch)) }
            end,
            T.nilable(T::Hash[Integer, Integer])
          )
        end

        # The lowest of some pitches, or the upper one of two if it is struck in octaves.
        T::Sig::WithoutRuntime.sig { params(pitches: T::Array[Integer]).returns(Integer) }
        def bass_of(pitches)
          low = T.must(pitches.min)
          T.must(pitches.select { |pitch| ((pitch - low) % OCTAVE).zero? }.max)
        end

        # Whether the home note is an open bass string.
        T::Sig::WithoutRuntime.sig { params(tuning: String, shift: Integer).returns(T::Boolean) }
        def open_home?(tuning:, shift:)
          basses = Guitar::Fretboard.parse_tuning(tuning).first(Guitar::BASS_STRINGS)
          basses.any? { |string| ((string - @piece.song.home - shift) % OCTAVE).zero? }
        end
      end
    end
  end
end
