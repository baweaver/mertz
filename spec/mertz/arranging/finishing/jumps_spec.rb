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

        it "finds another string for the tune before it changes it" do
          mended = described_class.without(played([[5, 14]], [[5, 3]], lead: [0, 1]))
          expect(pitches(mended)).to(eq([[78], [67]]))
          expect(mended.steps.last.shape.frets).to(eq([12]))
        end

        # As in Elgar's Salut d'amour: a phrase ends on E3, and the next note is E5.
        it "moves a note of the tune to the octave of those around it if the jump is its own" do
          tab = played([[4, 4]], [[2, 2]], [[5, 12]], [[5, 11]], lead: [0, 1, 2, 3])
          mended = described_class.without(tab)
          expect(pitches(mended)).to(eq([[63], [64], [76], [75]]))
          expect(mended.markings.lead[SIXTEENTH]).to(eq(64))
        end

        # As in the full version of Brahms's Intermezzo, Op. 118 No. 6.
        it "gets by without a note of the tune that didn't fit on the strings" do
          tab = played([[4, 4]], [[2, 2]], [[5, 12]], [[5, 11]], lead: [0, 1, 2, 3])
          missing = tab.replaced(tab.steps, lead: tab.markings.lead.merge(2 * SIXTEENTH => 86))
          expect(pitches(described_class.without(missing))).to(eq(pitches(tab)))
        end

        # As in Rubinstein's Romance: a tune at the tenth fret, F#2 and the tune an octave lower.
        it "plays the note after the jump on another string if that helps" do
          mended = described_class.without(played([[5, 10]], [[0, 2]], [[4, 3]], lead: [0, 2]))
          expect(pitches(mended)).to(eq([[74], [54], [62]]))
          expect(mended.steps.map { |step| step.shape.frets }).to(eq([[10], [9], [7]]))
        end

        it "knows whether there is one" do
          expect(described_class.any?(played([[5, 14]], [[0, 3]]))).to(be(true))
          expect(described_class.any?(played([[5, 14]], [[0, 3]], bpm: 20.0))).to(be(false))
        end

        it "changes nothing if there is time, or no jump" do
          [
            played([[5, 14]], [[0, 3]], lead: [0], bpm: 20.0),
            played([[5, 3]], [[0, 3]], lead: [0])
          ].each { |tab| expect(described_class.without(tab)).to(be(tab)) }
        end
      end
    end
  end
end
