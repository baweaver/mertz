# typed: strict
# frozen_string_literal: true

require "midilib"
require "stringio"

module Mertz
  module Songs
    # Reads and writes MIDI files, and snaps the notes in them to a grid.
    module Midi
      extend T::Sig
      include Kernel

      class Unreadable < Error
      end

      Tick = T.type_alias { T.any(Integer, Float) }

      # What a file holds, in our own ticks. A file's ticks rarely divide evenly into
      # ours, so times stay fractions until quantise snaps them.
      class Song < T::Struct
        extend T::Sig

        # Semitones from a major key up to the minor one with the same signature.
        RELATIVE_MINOR = 9

        const :tracks, T::Array[T::Array[[Tick, Tick, Integer]]]

        # Tick, beats per minute.
        const :tempos, T::Array[[Float, Float]]

        # Tick, beats, beat type.
        const :meters, T::Array[[Integer, Integer, Integer]]

        # In ticks: how long the measure before the first full one is, or 0. MIDI doesn't say.
        const :pickup, Integer, default: 0

        # Where the first beat starts, for an excerpt that begins within one. Otherwise the pickup tells.
        const :origin, T.nilable(Integer)

        # Tick, sharps (or minus flats).
        const :keys, T::Array[[Tick, Integer]]

        # Notes that belong to the tune as the other half of its figure, if somebody has found them.
        const :figure, T::Set[Strike], factory: -> { Set.new }

        # Notes of a broken chord that runs on over the tune.
        const :over, T::Set[Strike], factory: -> { Set.new }

        # For each track, where its loudness changes.
        const :dynamics, T::Array[T::Array[Dynamics::Change]], default: []

        # Tick, and what a score says there, such as dolce.
        const :words, T::Array[[Integer, String]], default: []

        # The hammer-ons and pull-offs of guitar music.
        const :slurs, T::Set[Strike], factory: -> { Set.new }

        # Where the score gets gradually louder or softer.
        const :hairpins, T::Array[Loudness::Hairpin], default: []

        # Who plays each track, if the file says anything about it.
        const :players, T::Array[Player], default: []

        T::Sig::WithoutRuntime.sig { returns(T::Array[[Tick, Tick, Integer]]) }
        def notes = tracks.flatten(1)

        # Every measure up to a tick, or up to the end of the music.
        T::Sig::WithoutRuntime.sig { params(finish: Integer).returns(T::Array[Measure]) }
        def measures(finish: notes.map { |_, stop, _| stop.ceil }.max || 0) = Measure.count(meters, finish:, pickup:)

        # Its notes on the grid, and which grid each beat is on.
        T::Sig::WithoutRuntime.sig { returns([T::Array[Span], Grids]) }
        def quantised = Midi.quantise(notes, origin: first_beat)

        # The same for each track. All of them share a grid, so that two rhythms at once stay together.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Span]]) }
        def snapped
          all = quantised.first.group_by(&:last)
          tracks.map do |track|
            track.map { |start, _, pitch| T.must(all.fetch(pitch).min_by { |from, _, _| (from - start).abs }) }.uniq
          end
        end

        # The same song with other notes in its tracks.
        T::Sig::WithoutRuntime.sig { params(tracks: T::Array[T::Array[[Tick, Tick, Integer]]]).returns(Song) }
        def with_tracks(tracks)
          Song.new(tracks:, tempos:, meters:, pickup:, origin:, keys:, dynamics:, words:, slurs:, hairpins:)
        end

        # With a pickup of another length, in quarter notes.
        T::Sig::WithoutRuntime.sig { params(beats: Numeric).returns(Song) }
        def with_pickup(beats)
          length = (beats.to_f * BEAT).round
          full = T.must(Measure.count(meters, finish: 1).first).length
          unless (0..full).cover?(length)
            raise Error, "a pickup is from 0 to #{full.fdiv(BEAT).to_s.delete_suffix(".0")} quarter notes long"
          end

          length == pickup ? self : with(pickup: length, origin: nil)
        end

        # The dynamics of the highest track that has any, which is where the tune usually is.
        T::Sig::WithoutRuntime.sig { params(among: T::Array[Integer]).returns(T::Array[Dynamics::Change]) }
        def dynamics_of(among: dynamics.each_index.to_a)
          marked = among.select { |track| dynamics[track]&.any? }
          highest = marked.max_by { |track|
            notes = T.must(tracks[track])
            notes.sum(0.0, &:last) / [notes.size, 1].max
          }
          highest ? T.must(dynamics[highest]) : []
        end

        # The dynamics, words and hairpins, to print over a tab, with the words that the tempo asks for.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Tabs::Cue]) }
        def cues
          marks = dynamics_of.map { |tick, dynamic| Tabs::Cue.new(tick:, dynamic:) }
          said = [*words, *TempoWords.new(self).call].map { |tick, words| Tabs::Cue.new(tick:, words:) }
          Common::Sorting.stable_sort_by(
            [*marks, *said, *hairpins.map { |tick, hairpin| Tabs::Cue.new(tick:, hairpin:) }],
            &:tick
          )
        end

        # The pitch class of the note it is at home on. Music ends there, with that note in the bass. If the
        # key signature agrees, that settles it, though another note may sound for longer, such as the one
        # that repeats all through Asturias. Otherwise it goes by which notes last longest.
        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def home
          major = Theory::Semitones::FIFTHS_IN_SEMITONE * T.must(keys.last).last % OCTAVE
          minor = (major + RELATIVE_MINOR) % OCTAVE
          ending = last_bass
          # A minor chord may end with its third in the bass, which is the home note of the major key.
          if ending == major && ends_on?(minor) && !ends_on?((major + Theory::Semitones::FIFTHS_IN_SEMITONE) % OCTAVE)
            return minor
          end

          return ending if ending && [major, minor].include?(ending)

          weights = Array.new(OCTAVE, 0.0)
          notes.each { |start, stop, pitch| weights[pitch % OCTAVE] += stop - start }
          Theory::Key.from_weights(weights, signature: T.must(keys.first).last).tonic_pc
        end

        # The name of the lowest note that sounds at the very end.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        def last_bass
          low = last_pitches.min
          low % OCTAVE if low
        end

        # Whether a note of this name sounds at the very end.
        T::Sig::WithoutRuntime.sig { params(name: Integer).returns(T::Boolean) }
        def ends_on?(name) = last_pitches.any? { |pitch| pitch % OCTAVE == name }

        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def last_pitches
          finish = notes.map { |_, stop, _| stop }.max or return []
          notes.select { |_, stop, _| stop > finish - BEAT }.map(&:last)
        end

        # With another key signature, in sharps or minus flats.
        T::Sig::WithoutRuntime.sig { params(sharps: Integer).returns(Song) }
        def in_key(sharps)
          Song.new(
            tracks:,
            tempos:,
            meters:,
            pickup:,
            origin:,
            dynamics:,
            words:,
            slurs:,
            hairpins:,
            players:,
            keys: [[0.0, sharps]]
          )
        end

        T::Sig::WithoutRuntime.sig { params(bpm: Float).returns(Song) }
        def at_tempo(bpm)
          Song.new(
            tracks:,
            tempos: [[0.0, bpm]],
            meters:,
            pickup:,
            origin:,
            dynamics:,
            words:,
            slurs:,
            hairpins:,
            players:,
            keys:
          )
        end

        # The part between two ticks, as a song of its own.
        T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(Song) }
        def excerpt(from:, to:)
          Song.new(
            tracks: tracks.map { |track| Midi.cut_notes(track, from:, to:) },
            tempos: Midi.cut(tempos, from:, to:).map { |tick, bpm| [tick.to_f, bpm] },
            meters: Midi.cut(meters, from:, to:),
            pickup: from.zero? ? pickup : 0,
            origin: (first_beat - from) % BEAT,
            keys: Midi.cut(keys, from:, to:).map { |tick, sharps| [tick.to_f, sharps] },
            dynamics: dynamics.map { |changes| Midi.cut(changes, from:, to:) },
            words: Midi.cut(words, from:, to:),
            slurs: slurs.select { |tick, _| tick.between?(from, to - 1) }.to_set { |tick, pitch| [tick - from, pitch] },
            hairpins: Midi.cut(hairpins, from:, to:),
            players:
          )
        end

        # The notes of each track that has any, snapped to the grid.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Span]]) }
        def parts = tracks.reject(&:empty?).map { |track| Midi.quantise(track, origin: first_beat).first }

        # The tick where the first beat starts.
        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def first_beat = origin || pickup % BEAT
      end

      # What a file means when it doesn't say.
      DEFAULT_TEMPO = 100.0
      DEFAULT_METER = T.let([0, 4, 4].freeze, [Integer, Integer, Integer])
      DEFAULT_KEY = T.let([0.0, 0].freeze, [Float, Integer])

      HEADER = "MThd"

      # The tenth channel, counting from 0.
      PERCUSSION = 9

      VELOCITY = 80

      # Where a track says what it is called, and what plays it.
      NAMES = T.let([MIDI::META_SEQ_NAME, MIDI::META_INSTRUMENT].freeze, T::Array[Integer])

      # A file with more ticks in a quarter note than this counts time like a film, in frames.
      MOST_IN_QUARTER = 0x7fff

      # What a time signature says about the metronome.
      CLOCKS_IN_CLICK = 24
      THIRTY_SECONDS_IN_QUARTER = 8

      # At one tick, tempos and meters come first, then notes that stop, then notes
      # that start.
      SETTING = 0
      STOPPING = 1
      STARTING = 2

      # LilyPond signs its files, and so does Mertz.
      LILYPOND = "LilyPond"
      MERTZ = "Written by Mertz"

      # Ticks between two grid lines, and how much better triplets must fit to win.

      # Thirty-second notes.
      BINARY_GRID = 6

      # Triplets of thirty-second notes.
      TRIPLET_GRID = 4
      TRIPLET_ADVANTAGE = 0.8

      # How many ticks a note may come before its beat.
      EARLY = 1.5

      module_function

      # The notes that start between two ticks. One that goes on past the end is cut there.
      T::Sig::WithoutRuntime.sig do
        params(notes: T::Array[[Tick, Tick, Integer]], from: Integer, to: Integer)
          .returns(T::Array[[Tick, Tick, Integer]])
      end
      def cut_notes(notes, from:, to:)
        struck = notes.select { |start, _, _| start >= from && start < to }
        struck.map { |start, stop, pitch| [start - from, [stop, to].min - from, pitch] }
      end

      # Changes that each start at a tick, between two others. What held before still holds
      # at the start.
      T::Sig::WithoutRuntime.sig { params(changes: T.untyped, from: Integer, to: Integer).returns(T.untyped) }
      def cut(changes, from:, to:)
        held = changes.reverse_each.find { |change| change.first <= from }
        later = changes.select { |change| change.first > from && change.first < to }
        [held, *later].compact.map { |change| [[change.first - from, 0].max, *change.drop(1)] }
      end

      T::Sig::WithoutRuntime.sig { params(data: String).returns(Song) }
      def read(data)
        raise Unreadable, "not a MIDI file" unless data.b.start_with?(HEADER)

        sequence = parsed(data)
        tracks = sequence.tracks.map { |track| notes_in(track) }
        raise Unreadable, "no pitched notes" if tracks.all?(&:empty?)

        song = song_from(sequence, tracks:)
        return song if song.notes.none? { |_, stop, _| stop > Measure::LONGEST }

        raise Unreadable, "a MIDI file that says it goes on for days"
      end

      # midilib doesn't check what it reads, so a damaged file can make it fail in any way.
      T::Sig::WithoutRuntime.sig { params(data: String).returns(MIDI::Sequence) }
      def parsed(data)
        sequence = MIDI::Sequence.new
        begin
          sequence.read(StringIO.new(data))
        rescue StandardError => e
          raise Unreadable, "the MIDI file is cut short or damaged (#{e.message})"
        end

        return sequence if sequence.ppqn.between?(1, MOST_IN_QUARTER)

        raise Unreadable, "a MIDI file that counts time without quarter notes"
      end

      # Puts everything in a file on our own ticks.
      T::Sig::WithoutRuntime.sig do
        params(
          sequence: MIDI::Sequence,
          tracks: T::Array[T::Array[[Integer, Integer, Integer]]]
        )
          .returns(Song)
      end
      def song_from(sequence, tracks:)
        scale = BEAT.fdiv(sequence.ppqn)
        # A tempo of 0 says nothing.
        tempos = timed(sequence, kind: MIDI::Tempo).select { |_, event| event.tempo.positive? }
        tempos = tempos.map { |tick, event| [tick, MIDI::Tempo.mpq_to_bpm(event.tempo)] }
        meters = meters_in(sequence)
        keys = timed(sequence, kind: MIDI::KeySig).map { |tick, event| [tick, event.sharpflat] }
        Song.new(
          tracks: tracks.map { |notes| scaled(notes, by: scale) },
          tempos: tempos.empty? ? [[0.0, DEFAULT_TEMPO]] : tempos.uniq.sort,
          meters: meters.empty? ? [DEFAULT_METER] : meters.uniq.sort,
          keys: keys.empty? ? [DEFAULT_KEY] : keys.uniq.sort,
          dynamics: sequence.tracks.map { |track| dynamics_in(track, scale:) },
          players: players_in(sequence)
        )
      end

      # Who plays each track. A sound belongs to a channel, so the left hand of a piano often only has the one
      # that is chosen in the track of the right.
      T::Sig::WithoutRuntime.sig { params(sequence: MIDI::Sequence).returns(T::Array[Player]) }
      def players_in(sequence)
        sounds = sequence.tracks.flat_map(&:events).grep(MIDI::ProgramChange).group_by(&:channel)
        sequence.tracks.map do |track|
          channel = track.events.grep(MIDI::NoteOn).first&.channel
          names = track.events.grep(MIDI::MetaEvent).select { |event| NAMES.include?(event.meta_type) }
          name = names.map { |event| event.data_as_str.dup.force_encoding(Encoding::UTF_8).scrub }.uniq.join(" ")
          Player.new(name:, sound: sounds[channel]&.first&.program)
        end
      end

      T::Sig::WithoutRuntime.sig { params(sequence: MIDI::Sequence).returns(T::Array[[Integer, Integer, Integer]]) }
      def meters_in(sequence)
        timed(sequence, kind: MIDI::TimeSig).map do |tick, event|
          beats, beat_type = event.numerator, 1 << event.denominator
          raise Unreadable, "there is no meter #{beats}/#{beat_type}" unless Measure.possible?(beats, beat_type)

          [T.cast(tick.round(half: :even), Integer), beats, beat_type]
        end
      end

      # scale is how many of our ticks one of the file's is worth.
      T::Sig::WithoutRuntime.sig { params(track: MIDI::Track, scale: Float).returns(T::Array[Dynamics::Change]) }
      def dynamics_in(track, scale:)
        return written_in(track, scale:) if signed?(track.sequence, by: MERTZ)

        starts = track.events.grep(MIDI::NoteOn).reject { |event| event.channel == PERCUSSION }
        struck = starts.group_by(&:time_from_start).map do |time, together|
          [(time * scale).round, together.map(&:velocity).max]
        end

        names = signed?(track.sequence, by: LILYPOND) ? Dynamics::LILYPOND : Dynamics::USUAL
        Dynamics.changes(struck.sort, scale: names)
      end

      # What Mertz wrote down in a file of its own. There the tune is louder than the rest, which says nothing about the
      # dynamics.
      T::Sig::WithoutRuntime.sig { params(track: MIDI::Track, scale: Float).returns(T::Array[Dynamics::Change]) }
      def written_in(track, scale:)
        texts_in(track).filter_map { |event|
          name = event.data_as_str
          [(event.time_from_start * scale).round, name] if Dynamics::USUAL.key?(name)
        }
      end

      # Whether a program put its name in the file.
      T::Sig::WithoutRuntime.sig { params(sequence: MIDI::Sequence, by: String).returns(T::Boolean) }
      def signed?(sequence, by:)
        sequence.tracks.any? { |track| texts_in(track).any? { |event| event.data_as_str.include?(by) } }
      end

      T::Sig::WithoutRuntime.sig { params(track: MIDI::Track).returns(T::Array[MIDI::MetaEvent]) }
      def texts_in(track) = track.events.grep(MIDI::MetaEvent).select { |event| event.meta_type == MIDI::META_TEXT }

      # The events of one kind, each with its time in our own ticks.
      T::Sig::WithoutRuntime.sig do
        params(
          sequence: MIDI::Sequence,
          kind: T::Class[MIDI::Event]
        )
          .returns(T::Array[[Float, T.untyped]])
      end
      def timed(sequence, kind:)
        events = sequence.tracks.flat_map(&:events).grep(kind)
        events.map { |event| [event.time_from_start * BEAT.fdiv(sequence.ppqn), event] }
      end

      T::Sig::WithoutRuntime.sig do
        params(notes: T::Array[[Integer, Integer, Integer]], by: Float)
          .returns(T::Array[[Float, Float, Integer]])
      end
      def scaled(notes, by:) = notes.map { |start, stop, pitch| [start * by, stop * by, pitch] }

      # Every note in a track that isn't percussion, in the file's own ticks.
      T::Sig::WithoutRuntime.sig { params(track: MIDI::Track).returns(T::Array[[Integer, Integer, Integer]]) }
      def notes_in(track)
        starts = track.events.grep(MIDI::NoteOn).reject { |event| event.channel == PERCUSSION }
        starts.map { |event| [event.time_from_start, event.off.time_from_start, event.note] }
      end

      # Snaps each beat to a thirty-second grid or a triplet grid, whichever fits it
      # better. origin is where a beat starts. Returns the notes, and the grid used for each beat.
      T::Sig::WithoutRuntime.sig do
        params(notes: T::Array[[Tick, Tick, Integer]], origin: Integer).returns([T::Array[Span], Grids])
      end
      def quantise(notes, origin: 0)
        grids = grids_of(notes, origin:)
        # Doubled notes become one, as long as the longer.
        longest = T.let({}, T::Hash[Strike, Integer])
        notes.each do |start, stop, pitch|
          first = snap(start, grids:)
          last = snap(stop, grids:)
          last = first + grids.found.fetch(grids.beat_at(first), BINARY_GRID) if last <= first
          longest[[first, pitch]] = [last, longest.fetch([first, pitch], 0)].max
        end

        [longest.map { |(start, pitch), stop| [start, stop, pitch] }.sort, grids]
      end

      # The grid that suits each beat.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[[Tick, Tick, Integer]], origin: Integer).returns(Grids) }
      def grids_of(notes, origin:)
        beats = Grids.new(origin:)
        ticks = notes.flat_map { |start, stop, _| [start - origin, stop - origin] }
        together = ticks.group_by { |tick| beats.beat_at(tick + origin, early: EARLY) }
        beats.merge(together.transform_values { |inside| best_grid(inside) })
      end

      # A time on the grid of its beat.
      T::Sig::WithoutRuntime.sig { params(tick: Tick, grids: Grids).returns(Integer) }
      def snap(tick, grids:)
        grid = grids.found.fetch(grids.beat_at(tick, early: EARLY))
        grids.origin + nearest_line(tick - grids.origin, grid:)
      end

      T::Sig::WithoutRuntime.sig { params(tick: Tick, grid: Integer).returns(Integer) }
      def nearest_line(tick, grid:) = tick.fdiv(grid).round(half: :even).to_i * grid

      # ticks are counted from the start of a beat.
      T::Sig::WithoutRuntime.sig { params(ticks: T::Array[Tick]).returns(Integer) }
      def best_grid(ticks)
        triplets = misfit(ticks, grid: TRIPLET_GRID)
        triplets < misfit(ticks, grid: BINARY_GRID) * TRIPLET_ADVANTAGE ? TRIPLET_GRID : BINARY_GRID
      end

      # How far these times are from the grid, added up.
      T::Sig::WithoutRuntime.sig { params(ticks: T::Array[Tick], grid: Integer).returns(Float) }
      def misfit(ticks, grid:) = ticks.sum { |tick| (tick - nearest_line(tick, grid:)).abs }.to_f

      # A file with one track, with the tempo, meter, pickup, key, dynamics and words of another song. The block says how
      # hard a note is struck. Without it, that goes by the dynamics alone.
      T::Sig::WithoutRuntime.sig do
        params(
          notes: T::Array[Span],
          like: Song,
          velocity: T.nilable(T.proc.params(tick: Integer, pitch: Integer).returns(Integer))
        )
          .returns(String)
      end
      def write(notes, like:, &velocity)
        sequence = MIDI::Sequence.new
        sequence.ppqn = BEAT
        track = MIDI::Track.new(sequence)
        track.events = events_for(notes, like:, velocity:)
        track.recalc_delta_from_times
        sequence.tracks << track
        file = StringIO.new("".b)
        sequence.write(file)
        file.string
      end

      # Everything that happens, in the order it has to be written.
      T::Sig::WithoutRuntime.sig do
        params(
          notes: T::Array[Span],
          like: Song,
          velocity: T.nilable(T.proc.params(tick: Integer, pitch: Integer).returns(Integer))
        )
          .returns(T::Array[MIDI::Event])
      end
      def events_for(notes, like:, velocity:)
        events = settings_for(like) + (velocity ? texts_for(like) : [])
        changes = like.dynamics_of
        velocity ||= -> (tick, _) { velocity_at(tick, changes:) }
        notes = released(notes)
        events += notes.map { |_, stop, pitch|
          [[stop, STOPPING, pitch], MIDI::NoteOff.new(0, pitch, 0)]
        }
        events += notes.map { |start, _, pitch|
          [[start, STARTING, pitch], MIDI::NoteOn.new(0, pitch, velocity.call(start, pitch))]
        }
        events.sort_by(&:first).map do |(tick, _, _), event|
          event.time_from_start = tick
          event
        end
      end

      # A note ends where the same one is struck again, or it would end the new one too.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(T::Array[Span]) }
      def released(notes)
        following = T.let({}, T::Hash[Integer, Integer])
        notes.sort.reverse.map do |start, stop, pitch|
          again = following[pitch]
          following[pitch] = start
          [start, again && again > start ? [stop, again].min : stop, pitch]
        end
      end

      T::Sig::WithoutRuntime.sig { params(tick: Integer, changes: T::Array[Dynamics::Change]).returns(Integer) }
      def velocity_at(tick, changes:)
        _, name = changes.reverse_each.find { |start, _| start <= tick }
        name ? Dynamics::USUAL.fetch(name, VELOCITY) : VELOCITY
      end

      # MIDI can't mark a pickup, so it gets a meter of its own length. A length that no meter has, such as a
      # triplet, is left out.
      T::Sig::WithoutRuntime.sig { params(song: Song).returns(T::Array[[Integer, Integer, Integer]]) }
      def written_meters(song)
        length = Rational(song.pickup, BAR)
        _, beats, type = song.meters.first
        return song.meters if beats.nil? || type.nil? || length.zero? || length.denominator.digits(2).sum > 1

        short = [type, length.denominator].max
        opening = [0, (length * short).to_i, short]
        [opening, *song.meters.drop(1), [song.pickup, beats, type]].uniq(&:first).sort
      end

      # Who wrote the file, and its dynamics by name, since the velocities also say which note is the tune.
      T::Sig::WithoutRuntime.sig { params(song: Song).returns(T::Array[[[Integer, Integer, Integer], MIDI::Event]]) }
      def texts_for(song)
        [[0, MERTZ], *song.dynamics_of].map { |tick, said|
          [[tick, SETTING, 4], MIDI::MetaEvent.new(MIDI::META_TEXT, said.b)]
        }
      end

      # What a player is told, where it is told. Most programs show a marker over the notes.
      T::Sig::WithoutRuntime.sig { params(song: Song).returns(T::Array[[[Integer, Integer, Integer], MIDI::Event]]) }
      def markers_for(song)
        song.words.map { |tick, said| [[tick, SETTING, 3], MIDI::MetaEvent.new(MIDI::META_MARKER, said.b)] }
      end

      # Tempos, meters, keys and markers, each with what it is sorted by.
      T::Sig::WithoutRuntime.sig { params(song: Song).returns(T::Array[[[Integer, Integer, Integer], MIDI::Event]]) }
      def settings_for(song)
        tempos = song.tempos.map { |tick, bpm|
          [[tick.to_i, SETTING, 0], MIDI::Tempo.new(MIDI::Tempo.bpm_to_mpq(bpm).to_i)]
        }
        meters = written_meters(song).map { |tick, beats, type|
          exponent = type.bit_length - 1
          meter = MIDI::TimeSig.new(beats, exponent, CLOCKS_IN_CLICK, THIRTY_SECONDS_IN_QUARTER)
          [[tick, SETTING, 1], meter]
        }
        keys = song.keys.map { |tick, sharps| [[tick.to_i, SETTING, 2], MIDI::KeySig.new(sharps, false)] }
        tempos + meters + keys + markers_for(song)
      end
    end
  end
end
