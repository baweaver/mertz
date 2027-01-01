# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # The tune of music that nobody says it of, such as a piano score: the line that moves like a voice,
    # and lies where an instrument has its tune.
    module FoundTune
      extend T::Sig

      # An instrument plays more of the time than a singer sings, so each note is worth this much more
      # than LeadVoice says.
      EAGER = 1.0

      # It also has its tune on top more often than a singer, who has a piano above. So the highest note is
      # worth more, unless a higher one started within a beat and still sounds, and so is every octave above
      # the middle. With both, two recordings of a song agree on as much, and a tune has fewer holes.
      TOP = 2.0
      OCTAVE_UP = 3.0

      # What is left under a broken chord is worth this much more.
      ALONE = 8.0

      # In ticks: how far around a note to look for what is high.
      NEAR = T.let(4 * BAR, Integer)

      # In ticks: how long two notes may sound together when one follows the other.
      LOOSE = 6

      # The same song with the tune as its first part, and all the rest as the second. A note that comes
      # between all the others isn't the tune, and neither is a broken chord over something slower.
      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).returns(Songs::Midi::Song) }
      def self.split(song)
        all = song.quantised.first.sort
        over = BrokenChords.in(all)
        figures = Pedals.in(all) | over
        played, spans = all.partition { |start, _, pitch| figures.include?([start, pitch]) }
        strands = strands_in(spans, song:, over:)
        divided(song, spans:, strands:, played:, over:)
      end

      # The song in two parts. played is what nobody would take for a tune, and over what runs on above it.
      T::Sig::WithoutRuntime.sig {
        params(
          song: Songs::Midi::Song,
          spans: T::Array[Span],
          strands: Strands,
          played: T::Array[Span],
          over: T::Set[Strike]
        )
          .returns(Songs::Midi::Song)
      }
      def self.divided(song, spans:, strands:, played:, over:)
        places = strands.call
        tune = places.sort.map { |place| spans.fetch(place) }
        Songs::Midi::Song.new(
          tracks: [tune, [*(spans - tune), *played].sort],
          tempos: song.tempos,
          meters: song.meters,
          pickup: song.pickup,
          origin: song.origin,
          dynamics: [song.dynamics_of],
          words: song.words,
          hairpins: song.hairpins,
          keys: song.keys,
          over:,
          figure: strands.figure.to_set { |place| spans.fetch(place).then { |start, _, pitch| [start, pitch] } }
        )
      end

      # The tune among the notes, and what goes with it.
      T::Sig::WithoutRuntime.sig {
        params(spans: T::Array[Span], song: Songs::Midi::Song, over: T::Set[Strike]).returns(
          Strands
        )
      }
      def self.strands_in(spans, song:, over:)
        measures = song.measures(finish: spans.map { |_, stop, _| stop }.max || 0)
        places = LeadVoice.new(spans, measures:, bonus: worth(spans, over:)).places
        Strands.new(spans, places: HeldNotes.new(spans).without_chords(places))
      end

      # What each note is worth for where it lies. spans are in order of time.
      # Where a broken chord runs on over them, one of them has to be the tune.
      # octave_up is what an octave above the middle is worth.
      T::Sig::WithoutRuntime.sig {
        params(spans: T::Array[Span], over: T::Set[Strike], octave_up: Float).returns(T::Array[Float])
      }
      def self.worth(spans, over: Set.new, octave_up: OCTAVE_UP)
        running = over.map(&:first).uniq.sort
        around = Common::Surroundings.along(spans, at: spans.map(&:first), within: NEAR) { true }
        around.ask do |span, near, index|
          middle = [index, *near].sum(0.0) { |other| T.must(spans[other]).last } / (near.size + 1)
          under = running.bsearch { |tick| tick >= span.first }&.then { |tick| tick < span.first + BEAT }
          EAGER + (under ? ALONE : 0.0) + (top?(spans, index) ? TOP : 0.0) + octave_up * (span.last - middle) / OCTAVE
        end
      end

      T::Sig::WithoutRuntime.sig { params(spans: T::Array[Span], index: Integer).returns(T::Boolean) }
      def self.top?(spans, index)
        start, _, pitch = T.must(spans[index])
        together = spans.drop(index + 1).take_while { |from, _, _| from == start }
        return false if together.any? { |_, _, other| other > pitch }

        recent = (0...index).reverse_each.lazy.map { |at| T.must(spans[at]) }.take_while { |from, _, _|
          from > start - BEAT
        }
        recent.none? { |_, stop, other| other > pitch && stop > start + LOOSE }
      end
    end
  end
end
