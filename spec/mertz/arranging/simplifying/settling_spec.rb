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

        # A slow tune on the first string, and under it an E that jumps to the twelfth fret and back for a thirty-second.
        def hurried
          tune = (0...8).map { |beat| [beat * BEAT, beat * BEAT + BEAT, 64] }
          under = (0...8).flat_map { |beat|
            [[0, 42], [42, 48]].zip([[41, 57], [49, 61]]).flat_map { |(start, stop), pitches|
              pitches.map { |pitch| [beat * BEAT + start, beat * BEAT + stop, pitch] }
            }
          }
          Converter
            .new(blank_song.with(tracks: [(tune + under).sort]), title: "x", octaves: false)
            .tab(
              tuning: "standard",
              markings: Tabs::Markings.new(lead: tune.to_h { |start, _, pitch| [start, pitch] })
            )
        end

        it "leaves out what the hand has no time for, and nothing else" do
          tab = hurried
          late = Guitar::Haste.in(tab.steps, clock: tab.clock)
          expect(late).not_to(be_empty)
          easy = described_class.new(tab, notebook: Notebook.new(tab)).unhurried
          expect(Guitar::Haste.in(easy.steps, clock: easy.clock).size).to(be < late.size)
          expect(easy.markings.lead).to(eq(tab.markings.lead))
          expect(easy.steps.map(&:tick)).to(include(*tab.markings.lead.keys))
          expect(easy.shed).to(eq(tab.spans.size - easy.spans.size))
        end

        it "leaves a tab alone that has time for everything" do
          calm = tab([[45, 64]], bpm: 50.0)
          expect(described_class.new(calm, notebook: Notebook.new(calm)).unhurried).to(equal(calm))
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
