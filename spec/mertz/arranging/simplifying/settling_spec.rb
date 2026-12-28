# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Settling do
        # A tune in eighths over a chord with each, in two harmonies far from each other.
        def tab(chords, lead: true, bpm: 100.0)
          notes = Array.new(32) { |at|
            chords[at % chords.size].map { |pitch| [at * EIGHTH, at * EIGHTH + EIGHTH, pitch] }
          }
          top = lead ? notes.to_h { |struck| [struck.first.first, struck.map(&:last).max] } : {}
          Converter
            .new(blank_song.with(tracks: [notes.flatten(1)], tempos: [[0.0, bpm]]), title: "x", octaves: false)
            .tab(tuning: "standard", markings: Tabs::Markings.new(lead: top))
        end

        def settled(tab) = described_class.new(tab, notebook: Notebook.new(tab)).call

        let(:far) { [[46, 58, 62, 70], [51, 63, 67, 75], [49, 61, 65, 73]] }

        it "gives the hand a rest, and keeps the tune, the first basses and the rhythm" do
          busy = tab(far)
          expect(described_class.needed?(busy)).to(be(true))
          easy = settled(busy)
          expect(described_class.needed?(easy)).to(be(false))
          expect(easy.markings.lead).to(eq(busy.markings.lead))
          expect(easy.steps.map(&:tick)).to(eq(busy.steps.map(&:tick)))
          expect(easy.steps.map { |step| step.ends.keys.max }).to(eq(busy.markings.lead.values))
          firsts = [busy, easy].map { |one|
            one.steps.select { |step| (step.tick % BAR).zero? }.map { |step| step.ends.keys.min }
          }
          expect(firsts.last).to(eq(firsts.first))
          expect(easy.shed).to(eq(busy.spans.size - easy.spans.size))
        end

        it "keeps a note that rubs against the tune" do
          rubbing = far.map { |chord| [*chord, chord.max - 11].uniq.reject { |pitch| pitch == chord.max - 12 } }
          busy = tab(rubbing)
          easy = settled(busy)
          expect(easy.spans.size).to(be < busy.spans.size)
          expect(easy.steps).to(
            all(
              satisfy { |step|
                step.ends.keys.combination(2).any? { |one, other| (one - other) % 12 == 1 || (other - one) % 12 == 1 }
              }
            )
          )
        end

        it "leaves a tab alone that is calm enough, and one whose tune nobody knows" do
          calm, unknown = tab(far, bpm: 50.0), tab(far, lead: false)
          expect(settled(calm)).to(equal(calm))
          expect(Guitar::Grips.new(unknown.steps, clock: unknown.clock).over).not_to(be_empty)
          expect(settled(unknown)).to(equal(unknown))
        end
      end
    end
  end
end
