# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # A MusicXML score as a song, with a track for each staff.
    module FromScore
      extend T::Sig

      # order is that of the measures, for a score whose repeats are written out.
      T::Sig::WithoutRuntime.sig {
        params(score: Scores::Score, order: T.nilable(T::Array[Integer])).returns(Midi::Song)
      }
      def self.from(score, order: nil)
        score = score.played(order) if order
        bars = order ? joined(score.bars) : score.bars
        staves = staves(score)
        Midi::Song.new(
          tracks: staves.map { |notes| notes.map { |note| span(note) } },
          tempos: tempos(score),
          meters: meters(bars),
          pickup: (pickup(score) * BEAT).round,
          keys: [[0.0, T.must(score.bars.first).fifths]],
          dynamics: Array.new(staves.size) { dynamics(score) },
          words: score.words.map { |onset, said| [(onset * BEAT).round, said] }.uniq,
          slurs: slurs(score),
          hairpins: hairpins(score),
          players: staves.map { |notes| player(score, part: T.must(notes.first).part) }
        )
      end

      # The notes of each staff, in the order of the page.
      T::Sig::WithoutRuntime.sig { params(score: Scores::Score).returns(T::Array[T::Array[Scores::Note]]) }
      def self.staves(score)
        order = score.document.root.get_elements("part").map { |part| part.attributes["id"] }
        staves = score.notes.group_by { |note| [note.part, note.staff] }
        staves.sort_by { |(part, staff), _| [order.index(part) || 0, staff] }.map(&:last)
      end

      # What the score says about a part. It counts the sounds of MIDI from 1.
      T::Sig::WithoutRuntime.sig { params(score: Scores::Score, part: String).returns(Player) }
      def self.player(score, part:)
        about = score.document.root.get_elements("part-list/score-part").find { |one| one.attributes["id"] == part }
        name, sound = %w[part-name midi-instrument/midi-program].map { |path| about&.elements&.[](path)&.text }
        Player.new(name:, sound: sound&.to_i&.pred, words: score.singers.include?(part))
      end

      # The notes that a guitarist slurs.
      T::Sig::WithoutRuntime.sig { params(score: Scores::Score).returns(T::Set[Strike]) }
      def self.slurs(score)
        score.notes.select(&:slurred).to_set { |note| [(note.onset * BEAT).round, note.midi] }
      end

      # The printed dynamics that this can also play and print. Each voice may repeat them.
      T::Sig::WithoutRuntime.sig { params(score: Scores::Score).returns(T::Array[Dynamics::Change]) }
      def self.dynamics(score)
        known = score.dynamics.select { |_, name| Dynamics::USUAL.key?(name) }
        placed = known.map { |onset, name| [(onset * BEAT).round, name] }
        Dynamics.merged(placed.sort.uniq(&:first))
      end

      # One hairpin after another. A guitar has one loudness, so where the hands or the parts have their own, the one that
      # starts first counts, and of two together the longer one.
      T::Sig::WithoutRuntime.sig { params(score: Scores::Score).returns(T::Array[Loudness::Hairpin]) }
      def self.hairpins(score)
        free = 0r
        found = T.let([], T::Array[Loudness::Hairpin])
        score.hairpins.sort_by { |start, stop, _| [start, -stop] }.each do |start, stop, name|
          next if start < free

          found.pop if start == free && found.any?
          found << [(start * BEAT).round, name] << [(stop * BEAT).round, Loudness::STOP]
          free = stop
        end

        found
      end

      # The length of an opening measure that is shorter than its meter, in quarter notes.
      T::Sig::WithoutRuntime.sig { params(score: Scores::Score).returns(Float) }
      def self.pickup(score)
        first = T.must(score.bars.first)
        full = Rational(4 * first.beats, first.beat_type)
        first.length < full ? first.length.to_f : 0.0
      end

      T::Sig::WithoutRuntime.sig { params(note: Scores::Note).returns([Integer, Integer, Integer]) }
      def self.span(note) = [(note.onset * BEAT).round, (note.finish * BEAT).round, note.midi]

      # What a program would play it at, since words like Lento have no number.
      T::Sig::WithoutRuntime.sig { params(score: Scores::Score).returns(T::Array[[Float, Float]]) }
      def self.tempos(score)
        written = score.tempos.map { |onset, bpm| [(onset * BEAT).to_f, bpm] }
        # The last of several in one place is the one that counts.
        changes = written.to_h.sort
        first = changes.first
        return [[0.0, Midi::DEFAULT_TEMPO]] unless first

        [[0.0, first.last], *changes.drop(1)]
      end

      # A measure that is split in two at a repeat gets a meter for each part, so that the
      # barlines after it stay where they are. A short one at either end is a pickup, or
      # what the pickup took from the last measure.
      T::Sig::WithoutRuntime.sig { params(bars: T::Array[Scores::Bar]).returns(T::Array[[Integer, Integer, Integer]]) }
      def self.meters(bars)
        ends = [bars.first, bars.last]
        meters = bars.map { |bar|
          beats, beat_type = ends.include?(bar) ? [bar.beats, bar.beat_type] : meter(bar)
          [(bar.start * BEAT).round, beats, beat_type]
        }
        changes = meters.chunk_while { |one, other| one.drop(1) == other.drop(1) }
        changes.map { |same| T.must(same.first) }
      end

      # Without its repeat sign, a measure that was split there is one again, and so is the end of a repeat with
      # the pickup that it goes back to. The pickup at the beginning stays by itself.
      T::Sig::WithoutRuntime.sig { params(bars: T::Array[Scores::Bar]).returns(T::Array[Scores::Bar]) }
      def self.joined(bars)
        bars.each_with_object(T.let([], T::Array[Scores::Bar])) do |bar, all|
          last = T.must(all.last) if all.size > 1
          if last && whole?(last, bar)
            all[-1] = last.with(length: last.length + bar.length)
          else
            all << bar
          end
        end
      end

      # Whether two short measures make one.
      T::Sig::WithoutRuntime.sig { params(one: Scores::Bar, other: Scores::Bar).returns(T::Boolean) }
      def self.whole?(one, other)
        [one.beats, one.beat_type] == [other.beats, other.beat_type] &&
          [one, other].all? { |bar| bar.length.positive? } &&
          one.length +
          other.length == Rational(4 * one.beats, one.beat_type)
      end

      # What a measure's length amounts to, such as 2/4 for two beats of a measure in 3/4.
      T::Sig::WithoutRuntime.sig { params(bar: Scores::Bar).returns([Integer, Integer]) }
      def self.meter(bar)
        length = bar.length / 4
        return [bar.beats, bar.beat_type] if length == Rational(bar.beats, bar.beat_type)

        beat_type = [bar.beat_type, length.denominator].max
        [(length * beat_type).to_i, beat_type]
      end
    end
  end
end
