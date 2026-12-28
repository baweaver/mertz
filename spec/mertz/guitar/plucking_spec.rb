# typed: false
# frozen_string_literal: true

module Mertz
  module Guitar
    RSpec.describe Plucking do
      # Strings count from the first, as players say them. A list is a chord.
      def plucked(*strings, seconds: 0.25)
        moments = strings.each_with_index.map { |played, index|
          [Array(played).map { |string| STRINGS - string }.sort, index * seconds]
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

      it "takes the first of several fingerings that cost the same" do
        ways = Array.new(100) { |at| [(at % 2).to_f, {0 => at}, nil] }
        free = ways.select { |cost, _, _| cost.zero? }
        expect(Plucking.new.send(:best, ways)).to eq(free.first(Plucking::BEAM))
      end

      it "is printed in MusicXML with the fretting fingers" do
        tab = tab_of([[0, 48, 45], [48, 96, 57], [96, 144, 60], [144, 192, 64]])
        xml = tab.musicxml
        expect(xml.scan(%r{<pluck>(\w)</pluck>}).flatten).to match_array(%w[p i m a])
        expect(xml).to include("<fingering>")
      end
    end
  end
end
