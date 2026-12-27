# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module ArtSong
      RSpec.describe Rules do
        it "moves a wrong bass note to the chord" do
          # A minor, with A2 in the left hand
          held = [[0, 192, 57], [0, 192, 60], [0, 192, 64]]
          rules = Rules.new(
            reduction: Reduction.new(voice: [[0, 192, 64]], right: held, left: [[0, 192, 45]]),
            tuning: TabHelpers::STANDARD
          )
          draft = Draft.new(
            notes: [[0, 192, 47], [0, 192, 64]],
            melody: Set[[0, 64]],
            keep: Set[[0, 47]],
            soft: {}
          )
          rules.stay_in_harmony(draft)
          expect(draft.notes).to eq([[0, 192, 45], [0, 192, 64]])
          expect(draft.keep).to eq(Set[[0, 45]])
        end
      end

      RSpec.describe Rules do
        let(:left) { (0..3).map { |bar| [bar * BAR, (bar + 1) * BAR, Guitar::OPEN_A] } }
        let(:right) {
          left.flat_map { |start, stop, _| [57, 60, 64].map { |pitch| [start, stop, pitch] } }
        }
        let(:voice) { [[0, 4 * BAR, 69]] }
        let(:rules) do
          reduction = Reduction.new(voice:, right:, left:, shift: 0, low_bars: [])
          Rules.new(reduction:, tuning: Guitar::Fretboard.parse_tuning("standard"))
        end

        it "moves a bass that isn't in the chord, and drops other strangers" do
          draft = Draft.new(notes: [[0, 48, 46], [0, 48, 58], [0, 48, 64]])
          expect(rules.stay_in_harmony(draft)).to eq("1 bass notes moved, 1 notes removed")
          expect(draft.notes.map(&:last)).to eq([45, 64])
        end

        it "frees the hand under a high tune" do
          draft = Draft.new(notes: [[0, 48, 48], [0, 48, 81]], melody: Set[[0, 81]])
          rules.open_bass(draft)
          expect(draft.notes.map(&:last)).to eq([45, 81])
        end
      end
    end
  end
end
