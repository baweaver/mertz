# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Plucking do
      # Strings count from the first, as players say them. A list is a chord.
      def plucked(*strings, seconds: 0.25)
        moments = strings.each_with_index.map { |played, index|
          [Array(played).map { |string| Hand::STRINGS - string }.sort, index * seconds]
        }
        Plucking.new.through(moments).zip(moments).map { |pluck, (played, _)|
          played.map { |string| pluck.finger(string) }.join
        }
      end

      it "plays an arpeggio with a finger for each string" do
        expect(plucked(5, 3, 2, 1, 2, 3)).to eq(%w[p i m a m i])
      end

      it "alternates on one string" do
        fingers = plucked(1, 1, 1, 1, 1, 1, seconds: 0.15)
        expect(fingers.each_cons(2).none? { |one, other| one == other }).to be(true)
        expect(fingers).not_to include("p")
      end

      it "puts the thumb on the bass and higher strings under higher fingers" do
        expect(plucked([6, 3, 2, 1])).to eq(["pima"])
        expect(plucked([5, 2])).to eq(["pm"])
      end

      it "sweeps the thumb over a chord of more than four notes" do
        expect(plucked([6, 5, 4, 3, 2, 1]).first).to match(/\Appp?i?m?a\z|\Ap+\z|\App+im?a?\z/)
      end

      it "costs more when the same strings come faster" do
        slow, fast = [0.5, 0.08].map { |gap|
          moments = Array.new(12) { |index| [[4 + index % 2], index * gap] }
          Plucking.new.through(moments).sum(&:cost)
        }
        expect(fast).to be > 2 * slow
      end

      it "is printed in MusicXML with the fretting fingers" do
        tab = tab_of([[0, 48, 45], [48, 96, 57], [96, 144, 60], [144, 192, 64]])
        xml = tab.musicxml
        expect(xml.scan(%r{<pluck>(\w)</pluck>}).flatten).to match_array(%w[p i m a])
        expect(xml).to include("<fingering>")
      end
    end

    RSpec.describe ChordChanges do
      def steps(*chords)
        notes = chords.each_with_index.flat_map { |chord, index|
          places(chord).map { |pitch, _, _| [index * BEAT, (index + 1) * BEAT, pitch] }
        }
        exact = chords.each_with_index.to_h { |chord, index|
          [index * BEAT, places(chord).map { |_, string, fret| [string, fret] }]
        }
        converter = Converter.new(blank_song.with(tracks: [notes]), title: "x", octaves: false)
        converter.tab(tuning: "standard", constraints: Constraints.new(exact:))
      end

      def cost(*chords) = steps(*chords).then { |tab| ChordChanges.costs(tab.steps, clock: tab.clock).sum }

      it "costs nothing to hold a chord, or to keep fingers down" do
        expect(cost("x 3 2 0 1 0", "x 3 2 0 1 0")).to eq(0)
        expect(cost("x 3 2 0 1 0", "x 0 2 2 1 0")).to be < cost("x 3 2 0 1 0", "x x 0 2 3 2")
      end

      it "costs less to slide a shape than to change it" do
        expect(cost("x x 2 2 2 x", "x x 7 7 7 x")).to be < cost("x x 2 2 2 x", "3 2 0 0 0 3")
      end
    end
  end
end
