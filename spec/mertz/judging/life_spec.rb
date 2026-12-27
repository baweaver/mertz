# typed: false
# frozen_string_literal: true

module Mertz
  module Judging
    RSpec.describe Life do
      let(:measures) { Songs::Measure.count([[0, 4, 4]], finish: 12 * BAR) }

      # Twelve measures of a tune, with accompaniment in the places that the block gives for each.
      def answers(&places)
        moments = measures.each_with_index.flat_map { |measure, bar|
          under = places.call(bar)
          (0...8).filter_map do |eighth|
            place = eighth * EIGHTH
            sung = eighth.even? && !(bar % 4 == 3 && eighth > 2)
            notes = [
              *(Oddities::Note.new(pitch: 72 + bar % 5, stop: measure.start + place + EIGHTH, tune: true) if sung),
              *(under.include?(place) ? [48, 52 + eighth].map { |pitch|
                Oddities::Note.new(pitch:, stop: measure.stop, tune: false)
              } : [])
            ]
            tick = measure.start + place
            Oddities::Moment.new(tick:, seconds: tick / 48.0, measure:, notes:) if notes.any?
          end
        }
        tune = moments.filter_map { |one| one.notes.find(&:tune)&.then { |note| [one.tick, note.stop, note.pitch] } }
        described_class.new(moments, tune:).answers
      end

      it "tells phrases that differ from one figure under all of it" do
        flat = answers { [0, 48, 96, 144] }
        alive = answers { |bar| bar / 4 == 1 ? (0...8).map { |eighth| eighth * EIGHTH } : bar.even? ? [0] : [0, 96] }
        expect(flat[:contrast]).to(be < alive[:contrast])
        expect(flat[:variety]).to(be < 0.2)
        expect(alive[:variety]).to(be > 0.5)
      end

      it "has nothing to say about a piece without phrases" do
        expect(described_class.new([], tune: []).answers).to(eq({}))
      end
    end
  end
end
