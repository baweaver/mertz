# typed: false
# frozen_string_literal: true

module Mertz
  module Guitar
    RSpec.describe Fingering do
      # Moments as [tick, [[string, fret, length], ...]], one quarter note to a second. Returns the tab with new fingers.
      def fingered(*moments, tune: {})
        tuning = Fretboard.parse_tuning("standard")
        notes = moments.flat_map { |tick, places|
          places.map { |string, fret, length| [tick, tick + length, tuning[string] + fret] }
        }
        exact = moments.to_h { |tick, places| [tick, places.map { |string, fret, _| [string, fret] }] }
        song = blank_song.with(tracks: [notes], tempos: [[0.0, 60.0]])
        converter = Arranging::Converter.new(song, title: "x", octaves: false)
        tab = converter.tab(tuning: "standard", constraints: Constraints.new(exact:))
        described_class.of(tab.replaced(tab.steps, lead: tune), stay: true)
      end

      def fingers(tab) = tab.steps.map { |step| step.shape.fingers.values }

      it "doesn't take a finger from a note that still sounds" do
        tab = fingered([0, [[0, 3, BAR]]], [BEAT, [[3, 2, BEAT]]], [2 * BEAT, [[4, 3, BEAT]]])
        expect(fingers(tab).flatten.uniq.size).to(eq(3))
        expect(tab.steps.first.ends.values).to(eq([BAR]))
      end

      it "ends an open string where a barre comes down on it" do
        barre = [[1, 2, BEAT], [2, 2, BEAT], [4, 2, BEAT], [5, 2, BEAT], [0, 3, BEAT]]
        ends = [[3, barre], [3, [[1, 2, BEAT]]]].map { |open, next_one|
          fingered([0, [[open, 0, BAR]]], [BEAT, next_one]).steps.first.ends.values
        }
        expect(ends).to(eq([[BEAT], [BAR]]))
      end

      it "lets go of a note only when no hand can hold it" do
        tab = fingered([0, [[0, 1, BAR]]], [BEAT, [[3, 9, BEAT]]])
        expect(tab.steps.first.ends.values).to(eq([BEAT]))
      end

      it "keeps the tune rather than what lies under it" do
        far = [[0, [[5, 9, BAR], [1, 9, BAR]]], [BEAT, [[1, 6, BEAT], [2, 6, BEAT], [3, 6, BEAT]]]]
        tab = fingered(*far, tune: {0 => HIGH_E + 9})
        expect(tab.steps.first.ends[HIGH_E + 9]).to(eq(BAR))
      end

      it "gives neighbors a finger each instead of one that hops" do
        line = [[4, 5], [3, 5], [4, 6], [3, 7]].each_with_index.map { |(string, fret), at|
          [at * EIGHTH, [[string, fret, EIGHTH]]]
        }
        Common::Neighbors.in(fingers(fingered(*line)).flatten).each { |one, other| expect(one).not_to(eq(other)) }
      end

      it "plays the same place with the same finger again" do
        again = [0, 1, 2, 3].map { |beat| [beat * BEAT, [[1, 3, BEAT], [4, 1 + (beat % 2) * 2, BEAT]]] }
        low = fingered(*again).steps.map { |step| step.shape.fingers[1] }
        expect(low.uniq.size).to(eq(1))
      end

      # A line of eighth notes that the solver plays without a jump, at a tempo of 100.
      def line(pitches)
        notes = pitches.each_with_index.map { |pitch, at| [at * EIGHTH, (at + 1) * EIGHTH, pitch] }
        song = blank_song.with(tracks: [notes], tempos: [[0.0, 100.0]])
        Arranging::Converter.new(song, title: "x", octaves: false).tab(tuning: "standard", transpose: 0)
      end

      def jumps(tab)
        Common::Neighbors.in(tab.steps.select { |step| step.shape.hand }).count { |one, other|
          frets = Haste.gap(from: one.shape.frets, to: other.shape.frets)
          Haste.too_far?(frets, ticks: other.tick - one.tick, seconds: 0.3)
        }
      end

      it "makes no jump that is too far, where there was none" do
        [[77, 72, 65, 59, 67, 64], [74, 69, 65, 57, 52, 52], [76, 71, 65, 72, 65, 71]].each do |pitches|
          tab = line(pitches)
          expect([tab, described_class.of(tab)].map { |one| jumps(one) }).to(eq([0, 0]))
        end
      end

      it "ends a note when its string is struck again" do
        # What rings on the third string has to stop for the next one there.
        tab = fingered([0, [[3, 2, BEAT]]], [BEAT, [[3, 4, BEAT]]])
        ringing = tab.steps.map { |step|
          Step.new(tick: step.tick, ends: step.ends.transform_values { BAR }, shape: step.shape, cost: 0.0)
        }
        ends = described_class.of(tab.replaced(ringing), stay: true).steps.map { |step| step.ends.values }
        expect(ends).to(eq([[BEAT], [BAR]]))
      end

      # Measure 2 of Grieg's Arietta, where the first finger ran from fret 1 to fret 4 and to fret 3 of three strings.
      it "keeps the hand in place under a broken chord" do
        places = [[[1, 6], [5, 7]], [[2, 4]], [[3, 5], [5, 4]], [[4, 4]], [[5, 5]], [[2, 4]], [[3, 5]], [[4, 4]]]
        moments = places.each_with_index.map { |some, at|
          [at * EIGHTH, some.map { |string, fret| [string, fret, BEAT] }]
        }
        index = fingered(*moments).steps.flat_map { |step|
          step.shape.places.filter_map { |_, string, fret| fret if step.shape.fingers[string] == 1 }
        }
        expect(index.uniq).to(eq([4]))
      end

      it "changes no note" do
        moments = [0, [[1, 3, BEAT], [3, 0, BEAT]]], [BEAT, [[0, 3, BEAT], [4, 0, BEAT]]]
        expect(fingered(*moments).steps.map { |step| step.shape.pitches.sort }).to(eq([[48, 55], [43, 59]]))
      end
    end

    RSpec.describe Grasp do
      def on(*places)
        places.map { |finger, string, fret| Held.new(finger:, string:, fret:, pitch: 0, stop: 0, worth: 0.0) }
      end

      it "knows what one hand holds" do
        expect(described_class.holds?(on([1, 3, 2], [3, 1, 3]))).to(be(true))
        expect(described_class.holds?(on([3, 3, 2], [1, 1, 3]))).to(be(false))
        expect(described_class.holds?(on([1, 0, 1], [2, 1, 6]))).to(be(false))
        expect(described_class.holds?(on([2, 0, 3], [2, 1, 3]))).to(be(false))
      end

      it "lets the little finger come down a fret lower than the ring finger, far enough from it" do
        expect(described_class.holds?(on([3, 1, 6], [4, 5, 5]))).to(be(true))
        expect(described_class.holds?(on([3, 3, 6], [4, 5, 5]))).to(be(false))
      end

      it "doesn't like the little finger past the ring finger" do
        natural = described_class.cost(on([3, 3, 7], [4, 5, 7]))
        expect(described_class.cost(on([4, 3, 7], [3, 5, 7]))).to(be > natural)
        expect(described_class.cost(on([4, 1, 6], [3, 5, 5]))).to(be > described_class.cost(on([3, 1, 6], [4, 5, 5])))
      end

      it "leaves the hand where it was for a finger beside another" do
        expect(described_class.seat(on([3, 3, 7], [4, 5, 7]), before: 4)).to(eq(4))
        expect(described_class.seat(on([1, 3, 7]), before: 4)).to(eq(7))
      end

      it "lets only the first finger lie across strings, and not over an open one" do
        expect(described_class.holds?(on([1, 2, 5], [1, 4, 5]))).to(be(true))
        expect(described_class.holds?(on([1, 2, 5], [1, 4, 5]), open: [3])).to(be(false))
        expect(described_class.holds?(on([1, 2, 5], [1, 4, 5]), open: [1])).to(be(true))
      end
    end
  end
end
