# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # What stays the same in every attempt.
      class Piece < T::Struct
        extend T::Sig

        const :song, Songs::Midi::Song
        const :title, String
        const :voices, Division
        const :measures, T::Array[Songs::Measure]

        # What accompanies the tune, with chords that ring instead of being struck again.
        const :played, Line

        # The inner voices that a demanding piece should keep.
        const :lines, T::Array[T::Array[Span]]

        # Only an instrument's tune has a choice of where to lie.
        const :character, T.nilable(Songs::Character)

        T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song, title: String, tune: Symbol).returns(Piece) }
        def self.of(song, title:, tune:)
          voices = Division.new(song, kind: tune)
          finish = [*voices.sung, *voices.played].map(&:stop).max || 0
          measures = song.measures(finish:)
          played = Sustained.new(voices.played, tune: voices.tune, measures:).call
          new(
            song:,
            played:,
            title:,
            voices:,
            measures:,
            lines: lines_of(song, played:, tune: voices.tune, measures:),
            character: (Songs::Character.new(song, written: false) if tune == :line)
          )
        end

        T::Sig::WithoutRuntime.sig {
          params(song: Songs::Midi::Song, played: Line, tune: Line, measures: T::Array[Songs::Measure]).returns(
            T::Array[T::Array[Span]]
          )
        }
        def self.lines_of(song, played:, tune:, measures:)
          sung = tune.to_set { |note| [note.start, note.pitch] }
          others = played.map(&:span).reject { |start, _, pitch| sung.include?([start, pitch]) }
          lines = Voices::InnerLines.new(others.sort, count: Grading::Demand.new(song).lines, measures:)
          [*lines.call.map(&:sort), lines.bass]
        end
      end

      # A tune in one key and tuning, at any fullness.
      class Attempt
        extend T::Sig

        # How many times its price a note may cost that rings for long.
        LONG_MISSED = 3.0

        T::Sig::WithoutRuntime.sig do
          params(piece: Piece, tuning: String, shift: Integer, down: Integer)
            .void
        end
        def initialize(piece, tuning:, shift:, down: 0)
          @piece = piece
          @tuning = tuning
          @shift = shift
          @lowest = T.let(T.must(Guitar::Fretboard.parse_tuning(tuning).first), Integer)
          @changes = T.let(octaves(down:), T::Array[Octaves::Change])
          @tune = T.let(moved(piece.voices.tune).map { |note| note.up(note.pitch < @lowest ? OCTAVE : 0) }, Line)
          @support = T.let(supported, Support)
        end

        T::Sig::WithoutRuntime.sig { returns(Line) }
        attr_reader :tune

        T::Sig::WithoutRuntime.sig { returns(Support) }
        attr_reader :support

        T::Sig::WithoutRuntime.sig { returns(T::Array[Songs::Measure]) }
        def measures = @piece.measures

        # The same without what is left of figures that mostly went, so that nothing limps. The bass stays. A
        # tune that has a figure of its own is left alone.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, most: Integer, worth: Float).returns(Tabs::Tab) }
        def even(tab, most:, worth:)
          gait = Voices::Gait.new([*@tune, *@piece.played].map(&:start), tune: @tune.to_set(&:start), measures:)
          return tab if @support.figure.any?

          stray = gait.stray(tab.steps.to_set(&:tick))
          stray.empty? ? tab : tab(most:, worth:, without: stray)
        end

        # One guitar of a duet. The notes all stay, and extra are there if the hand has room.
        T::Sig::WithoutRuntime.sig { params(notes: Line, lead: Line, extra: Line, name: String).returns(Tabs::Tab) }
        def part(notes, lead:, extra:, name:)
          kept = notes.to_set { |note| [note.start, note.pitch] }
          soft = extra.to_h { |note| [[note.start, note.pitch], Support::DUET_PRICE] }
          soft = soft.reject { |strike, _| kept.include?(strike) }
          sung = lead.to_h { |note| [note.start, note.pitch] }
          Converter
            .new(song_with([*notes, *extra]), title: "#{@piece.title}, #{name}", octaves: false)
            .tab(
              tuning: @tuning,
              constraints: Guitar::Constraints.new(held: kept, tune: sung.to_a.to_set, soft:),
              markings: Tabs::Markings.new(lead: sung, cues: @piece.song.cues)
            )
            .transposed(by: @shift)
        end

        # The same an octave down.
        T::Sig::WithoutRuntime.sig { returns(Attempt) }
        def lower = Attempt.new(@piece, tuning: @tuning, shift: @shift, down: 1)

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def lowest_sung = @tune.map(&:pitch).min || 0

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def highest_sung = @tune.map(&:pitch).max || 0

        # The mean pitch of the tune.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def height = Octaves.height_of(@tune)

        # most is how many notes go between at once, and worth is from 1 down. without are ticks where none do, and
        # beam is how many ways to finger it to keep in mind.
        T::Sig::WithoutRuntime.sig {
          params(most: Integer, worth: Float, without: T::Set[Integer], beam: Integer).returns(Tabs::Tab)
        }
        def tab(most:, worth:, without: Set.new, beam: Guitar::Solver::BEAM)
          lead = @tune.to_h { |note| [note.start, note.pitch] }
          inner = @support.inner(most:).map(&:first).reject { |note| without.include?(note.start) }
          Converter
            .new(
              song_with([*@tune, *@support.bass, *inner]),
              title: @piece.title,
              octaves: false
            )
            .tab(
              tuning: @tuning,
              constraints: constraints(lead.to_a.to_set, soft: prices(most:, worth:)),
              markings: markings(lead:, most:),
              beam:
            )
            .transposed(by: @shift)
        end

        private

        T::Sig::WithoutRuntime.sig { params(lead: T::Hash[Integer, Integer], most: Integer).returns(Tabs::Markings) }
        def markings(lead:, most:)
          Tabs::Markings.new(
            lead:,
            cues: @piece.song.cues,
            lines: lines(most:),
            figure: @support.figure,
            over: @support.bells
          )
        end

        # What has to stay, and what may go at a price.
        T::Sig::WithoutRuntime.sig {
          params(sung: T::Set[Strike], soft: T::Hash[Strike, Integer]).returns(Guitar::Constraints)
        }
        def constraints(sung, soft:)
          soft = soft.reject { |strike, _| sung.include?(strike) }
          sung |= alone
          soft = soft.reject { |strike, _| alone.include?(strike) }
          voices = @support.voices.select { |strike, _| soft.key?(strike) }
          Guitar::Constraints.new(held: sung, tune: sung, soft:, voices:)
        end

        # A bass where nothing else goes on. Without it there would be silence.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Strike]) }
        def alone
          @alone ||= T.let(
            begin
              times = @tune.map(&:start)
              bass = @support.bass.select { |note|
                near = times.bsearch { |start| start > note.start - BEAT }
                near.nil? || near >= note.start + BEAT
              }
              bass.to_set { |note| [note.start, note.pitch] }
            end,
            T.nilable(T::Set[Strike])
          )
        end

        # The notes between that belong to a voice of their own.
        T::Sig::WithoutRuntime.sig { params(most: Integer).returns(T::Set[Strike]) }
        def lines(most:)
          found = @support.inner(most:).filter_map { |note, role|
            [note.start, note.pitch] if role == :line
          }
          found.to_set
        end

        T::Sig::WithoutRuntime.sig { params(down: Integer).returns(T::Array[Octaves::Change]) }
        def octaves(down:)
          measures = @piece.measures
          found = Octaves
            .new(
              @piece.voices,
              measures:,
              shift: @shift,
              lowest: @lowest,
              character: @piece.character,
              over: @piece.voices.over
            )
            .changes
          found.map { |tick, octave| [tick, octave - down] }
        end

        T::Sig::WithoutRuntime.sig { returns(Support) }
        def supported
          reach = Reach.new(@tuning)
          Support.new(
            @tune,
            played: moved(@piece.played),
            measures: @piece.measures,
            shift: @shift,
            lowest: @lowest,
            reach:,
            homes: @piece.played.map { |note| octave_at(note.start) },
            figure: @piece.song.figure,
            over: @piece.voices.over,
            bells: bells(reach:),
            still: @piece.voices.still,
            lines: @piece.lines.map { |line| line.map { |start, stop, pitch| [start, stop, pitch + @shift] } }
          )
        end

        # Bells as they were written => how many octaves up each goes, or nil if it has no room.
        T::Sig::WithoutRuntime.sig { params(reach: Reach).returns(T::Hash[Strike, T.nilable(Integer)]) }
        def bells(reach:)
          notes = @piece.played.select { |note| @piece.voices.bells.include?([note.start, note.pitch]) }
          octaves = Bells.new(notes.map { |note| note.up(@shift) }, tune: @tune, measures:, reach:).octaves
          octaves.transform_keys { |start, pitch| [start, pitch - @shift] }
        end

        T::Sig::WithoutRuntime.sig { params(line: Line).returns(Line) }
        def moved(line) = line.map { |note| note.up(@shift + OCTAVE * octave_at(note.start)) }

        # How many octaves up the tune is there.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Integer) }
        def octave_at(tick) = T.must(@changes.reverse_each.find { |start, _| start <= tick }).last

        T::Sig::WithoutRuntime.sig { params(notes: Line).returns(Songs::Midi::Song) }
        def song_with(notes)
          key = Theory::Semitones.transposed_key(T.must(@piece.song.keys.first).last, by: @shift)
          Songs::Midi::Song.new(
            tracks: [notes.map(&:span).uniq { |start, _, pitch| [start, pitch] }.sort],
            tempos: @piece.song.tempos,
            meters: @piece.song.meters,
            pickup: @piece.song.pickup,
            origin: @piece.song.origin,
            keys: [[0.0, key]]
          )
        end

        # A note that rings for long is missed for long.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(Float) }
        def missed(note) = Math.sqrt(note.length.fdiv(BEAT)).clamp(1.0, LONG_MISSED)

        T::Sig::WithoutRuntime.sig { params(most: Integer, worth: Float).returns(T::Hash[Strike, Integer]) }
        def prices(most:, worth:)
          inner = @support.inner(most:).to_h { |note, role|
            [[note.start, note.pitch], (Support::PRICES.fetch(role) * worth * missed(note)).round]
          }
          bass = @support.bass.to_h { |note|
            [[note.start, note.pitch], (@support.bass_price(note) * missed(note)).round]
          }
          inner.merge(bass)
        end
      end
    end
  end
end
