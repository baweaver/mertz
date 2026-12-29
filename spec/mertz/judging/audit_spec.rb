# typed: false
# frozen_string_literal: true

module Mertz
  module Judging
    RSpec.describe Audit do
      # One finger that goes from fret 1 to fret 9 in an eighth note.
      def jump_at(bpm)
        notes = [[0, EIGHTH, 65], [EIGHTH, BEAT, 73]]
        song = Songs::Midi::Song.new(
          tracks: [notes],
          tempos: [[0.0, bpm]],
          meters: [[0, 4, 4]],
          keys: [[0.0, 0]]
        )
        exact = {0 => [[5, 1]], EIGHTH => [[5, 9]]}
        in_folder do |folder|
          path = File.join(folder, "x.musicxml")
          tab = Arranging::Converter
            .new(song, title: "x", octaves: false)
            .tab(tuning: "standard", constraints: Guitar::Constraints.new(exact:))
          File.write(path, tab.musicxml)
          Audit.new(path).impossible
        end
      end

      # A chord on the open third string and the ninth fret, and the third fret a beat later. The ninth
      # fret is held until stop.
      def held_until(stop)
        song = blank_song.with(tracks: [[[0, BAR, 55], [0, BEAT, 59], [BEAT, BAR, 67]]])
        exact = {0 => [[3, 0], [2, 9]], BEAT => [[5, 3]]}
        in_folder do |folder|
          path = File.join(folder, "x.musicxml")
          tab = Arranging::Converter
            .new(song, title: "x", octaves: false)
            .tab(tuning: "standard", constraints: Guitar::Constraints.new(exact:))
          first, second = tab.steps
          first = Guitar::Step.new(tick: 0, ends: first.ends.merge(59 => stop), shape: first.shape, cost: 0.0)
          File.write(path, tab.replaced([first, second]).musicxml)
          Audit.new(path).impossible.values.flatten
        end
      end

      it "knows that a note of a chord can end before the others" do
        expect(held_until(BEAT)).to be_empty
        expect(held_until(BAR)).to eq(["frets 3-9 at once"])
      end

      # Chopin's étude Op. 25 No. 5, measures 3 and 4, as [ticks from the last moment, places as [string, fret]].
      let(:moments) do
        [
          [0, [[1, 0], [4, 0], [5, 3]]],
          [12, [[3, 2]]],
          [36, [[3, 1], [5, 2]]],
          [12, [[3, 2]]],
          [36, [[1, 3], [3, 5], [5, 5]]],
          [12, [[4, 0]]],
          [36, [[1, 2], [4, 0], [5, 3]]],
          [12, [[3, 2]]],
          [36, [[3, 1], [5, 2]]],
          [12, [[3, 2]]],
          [36, [[1, 2], [4, 0], [5, 3]]],
          [12, [[3, 2]]]
        ]
      end

      # Those frets at these tempos: what the audit finds, and what the tab itself says.
      def hurried(*tempos)
        tuning = Guitar::Fretboard::TUNINGS.fetch("standard")
        ticks = moments.map(&:first).each_with_object([]) { |by, all| all << all.last.to_i + by }
        exact = ticks.zip(moments.map(&:last)).to_h
        notes = exact.flat_map { |tick, places|
          places.map { |string, fret| [tick, tick + BEAT / 4, tuning[string] + fret] }
        }
        song = Songs::Midi::Song.new(tracks: [notes], tempos:, meters: [[0, 3, 4]], keys: [[0.0, 0]])
        tab = Arranging::Converter
          .new(song, title: "x", octaves: false)
          .tab(tuning: "standard", constraints: Guitar::Constraints.new(exact:))
        in_folder do |folder|
          path = File.join(folder, "x.musicxml")
          File.write(path, tab.musicxml)
          [Audit.new(path).hurried, Guitar::Haste.in(tab.steps, clock: tab.clock)]
        end
      end

      it "lists the moves that the tab's own data counts as hurried" do
        expect(hurried([0.0, 184.0])).to(eq([{1 => [2.25], 2 => [2.25]}, [60, 204]]))
        expect(hurried([0.0, 60.0])).to(eq([{}, []]))
      end

      it "goes by a tempo from where it is written" do
        expect(hurried([0.0, 60.0], [48.0, 184.0], [144.0, 60.0])).to(eq([{1 => [2.25]}, [60]]))
      end

      it "allows a jump that there is time for" do
        expect(jump_at(120.0).values.flatten).to eq(["8-fret jump in an 8th"])
        expect(jump_at(44.0)).to be_empty
      end
    end
  end
end
