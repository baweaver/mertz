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

      # In ticks: how far around a note to look for what is high.
      NEAR = T.let(4 * BAR, Integer)

      # In ticks: how long two notes may sound together when one follows the other.
      LOOSE = 6

      # The same song with the tune as its first part, and all the rest as the second. A note that comes
      # between all the others isn't the tune, and neither is a broken chord over something slower.
      sig { params(song: Songs::Midi::Song).returns(Songs::Midi::Song) }
      def self.split(song)
        all = Songs::Midi.quantise(song.notes).first.sort
        figures = Pedals.in(all) | BrokenChords.in(all)
        played, spans = all.partition { |start, _, pitch| figures.include?([start, pitch]) }
        strands = strands_in(spans, meters: song.meters)
        divided(song, spans:, strands:, played:)
      end

      # The song in two parts. played is what nobody would take for a tune.
      sig {
        params(song: Songs::Midi::Song, spans: T::Array[Span], strands: Strands, played: T::Array[Span])
          .returns(Songs::Midi::Song)
      }
      def self.divided(song, spans:, strands:, played:)
        places = strands.call
        tune = places.sort.map { |place| spans.fetch(place) }
        Songs::Midi::Song.new(
          tracks: [tune, [*(spans - tune), *played].sort],
          tempos: song.tempos,
          meters: song.meters,
          dynamics: [song.dynamics_of],
          words: song.words,
          keys: song.keys,
          figure: strands.figure.to_set { |place| spans.fetch(place).then { |start, _, pitch| [start, pitch] } }
        )
      end

      # The tune among the notes, and what goes with it.
      sig { params(spans: T::Array[Span], meters: T::Array[[Integer, Integer, Integer]]).returns(Strands) }
      def self.strands_in(spans, meters:)
        measures = Songs::Measure.count(meters, finish: spans.map { |_, stop, _| stop }.max || 0)
        places = LeadVoice.new(spans, measures:, bonus: worth(spans)).places
        Strands.new(spans, places:)
      end

      # What each note is worth for where it lies. spans are in order of time, and then of height.
      sig { params(spans: T::Array[Span]).returns(T::Array[Float]) }
      def self.worth(spans)
        around = Common::Surroundings.along(spans, at: spans.map(&:first), within: NEAR) { true }
        around.ask do |span, near, index|
          middle = [index, *near].sum(0.0) { |other| T.must(spans[other]).last } / (near.size + 1)
          EAGER + (top?(spans, index) ? TOP : 0.0) + OCTAVE_UP * (span.last - middle) / OCTAVE
        end
      end

      sig { params(spans: T::Array[Span], index: Integer).returns(T::Boolean) }
      def self.top?(spans, index)
        start, _, pitch = T.must(spans[index])
        return false if spans[index + 1]&.first == start

        recent = (0...index).reverse_each.lazy.map { |at| T.must(spans[at]) }.take_while { |from, _, _|
          from > start - BEAT
        }
        recent.none? { |_, stop, other| other > pitch && stop > start + LOOSE }
      end
    end
  end
end
