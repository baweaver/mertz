# typed: false
# frozen_string_literal: true

module Mertz
  module Judging
    RSpec.describe Heuristics do
      let(:idea) { [[0, 60], [48, 64], [72, 62], [96, 67], [144, 65]] }

      # One measure for each list of [place, pitch], all of it tune, over a bass that starts it.
      def moments(*bars)
        bars.each_with_index.flat_map { |bar, index|
          measure = Songs::Measure.new(
            number: index + 1,
            start: index * 192,
            stop: index * 192 + 192,
            beats: 4,
            beat_type: 4
          )
          bar.map { |place, pitch|
            tick = measure.start + place
            notes = [Oddities::Note.new(pitch:, stop: tick + 24, tune: true)]
            notes << Oddities::Note.new(pitch: 40, stop: measure.stop, tune: false) if place.zero?
            Oddities::Moment.new(tick:, seconds: tick / 96.0, measure:, notes:)
          }
        }
      end

      # As many measures that have nothing to do with each other.
      let(:random) do
        chance = Random.new(5)
        moments(
          *Array.new(16) {
            places = [0, *(1..15).to_a.sample(4, random: chance).sort]
            places.map { |place| [place * 12, 55 + chance.rand(25)] }
          }
        )
      end

      let(:written) {
        moments(*Array.new(16) { |bar| bar % 4 == 3 ? idea.map { |at, pitch| [at, pitch + 5] } : idea })
      }

      it "names every question of Musicality and says whose it is" do
        expect(described_class.credits.keys).to(match_array(Musicality::PARTS.values.flatten))
        expect(described_class.credits.values.map(&:by)).to(all(satisfy { |by| !by.empty? }))
        expect(described_class.credits.fetch(:auto_similarity).to_s).to(
          eq("Auto-similarity (after Shibata, Nakamura and Yoshii 2021)")
        )
      end

      it "tells a piece that is made of an idea from one that isn't, from every side" do
        good, bad = [written, random].map { |list| described_class.answers(list) }
        told = %i[
          auto_similarity
          short_structure
          middling_structure
          long_structure
          motifs_in_place
          tune_rhythms
          compression
          grooving_similarity
          familiar_chords
          expectation
          scale_consistency
        ]
        told.each { |name| expect(good.fetch(name)).to(be > bad.fetch(name), name.to_s) }
      end

      it "finds two measures alike by half of their notes and half of their lengths" do
        halves = moments(idea.first(4), [*idea.first(2), [72, 71], [96, 72]])
        # Three of five notes are in both, with the bass, and all five lengths.
        expect(described_class.answers(halves).fetch(:auto_similarity)).to(be_within(0.001).of((0.6 + 1.0) / 2))
      end

      it "knows an idea at another height, but not one that comes at another time" do
        up = idea.map { |place, pitch| [place, pitch + 3] }
        late = idea.map { |place, pitch| [place + 24, pitch] }
        answer = -> (*bars) { described_class.answers(moments(*bars)).fetch(:motifs_in_place) }
        expect(answer.call(idea, up)).to(eq(1.0))
        expect(answer.call(idea, late)).to(eq(0.0))
      end

      it "expects what it has heard before" do
        answer = -> (*bars) { described_class.answers(moments(*bars)).fetch(:expectation) }
        expect(answer.call(*[idea] * 8)).to(be > answer.call(*[idea] * 2))
      end

      it "says nothing about a single measure" do
        expect(described_class.answers(moments(idea))).to(eq({}))
      end
    end
  end
end
