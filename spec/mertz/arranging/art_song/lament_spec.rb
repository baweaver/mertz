# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module ArtSong
      RSpec.describe Lament do
        # Four measures of A minor: a long tune, chords and a bass.
        let(:left) { (0..3).map { |bar| [bar * BAR, (bar + 1) * BAR, 45] } }
        let(:right) { left.flat_map { |start, stop, _| [57, 60, 64].map { |pitch| [start, stop, pitch] } } }
        let(:tune) { left.map { |start, stop, _| [start, stop, 69] } }
        let(:draft) {
          Draft.new(notes: (left + tune).sort, melody: tune.to_set { |start, _, pitch| [start, pitch] }, soft: {})
        }

        before do
          reduction = Reduction.new(voice: tune, right:, left:)
          described_class.new(draft:, reduction:, tuning: TabHelpers::STANDARD).add
        end

        it "keeps every note that was there" do
          expect(draft.notes.map { |start, _, pitch| [start, pitch] }).to(
            include(*(left + tune).map { |start, _, pitch| [start, pitch] })
          )
        end

        it "only adds notes that may be left out again, from the chord and below the tune" do
          added = draft.notes.map { |start, _, pitch| [start, pitch] } -
            (left + tune).map { |start, _, pitch| [start, pitch] }
          expect(added).not_to(be_empty)
          expect(draft.soft.keys).to(include(*added))
          expect(added.map { |_, pitch| pitch % OCTAVE }.uniq - [9, 0, 4]).to(be_empty)
        end
      end
    end
  end
end
