# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      RSpec.describe Jumps do
        SIXTEENTH = BEAT / 4

        # A sixteenth for each step, given as [[string, fret], ...], with the first note of those in lead as the tune.
        def played(*steps, lead: [], bpm: 69.0)
          tuning = Guitar::Fretboard.parse_tuning("standard")
          exact = steps.each_with_index.to_h { |places, at| [at * SIXTEENTH, places] }
          notes = exact.flat_map { |tick, places|
            places.map { |string, fret| [tick, tick + SIXTEENTH, tuning[string] + fret] }
          }
          tune = lead.to_h { |at| [at * SIXTEENTH, steps[at].first.then { |string, fret| tuning[string] + fret }] }
          song = blank_song.with(tracks: [notes], tempos: [[0.0, bpm]])
          converter = Converter.new(song, title: "x", octaves: false)
          converter.tab(
            tuning: "standard",
            constraints: Guitar::Constraints.new(exact:),
            markings: Tabs::Markings.new(lead: tune)
          )
        end

        def pitches(tab) = tab.steps.map { |step| step.ends.keys.sort }

        # As in Schubert's Heidenröslein: the tune at the 14th fret, and G2 right after it.
        it "puts a bass on an open string that the hand can't get to" do
          tab = played([[5, 14]], [[0, 3]], [[3, 0]], lead: [0])
          mended = described_class.without(tab)
          expect(pitches(mended)).to(eq([[78], [55], [55]]))
          expect(mended.steps[1].ends).to(eq({55 => 2 * SIXTEENTH}))
        end

        it "leaves the tune where it is, and moves what it is played with" do
          tab = played([[0, 3]], [[5, 14], [3, 12]], lead: [1])
          expect(pitches(described_class.without(tab))).to(eq([[55], [67, 78]]))
        end

        it "changes nothing if there is time, or nothing but the tune" do
          [
            played([[5, 14]], [[0, 3]], lead: [0], bpm: 20.0),
            played([[5, 14]], [[5, 3]], lead: [0, 1]),
            played([[5, 3]], [[0, 3]], lead: [0])
          ].each { |tab| expect(described_class.without(tab)).to(be(tab)) }
        end
      end
    end
  end
end
