# typed: false
# frozen_string_literal: true

module Mertz
  module Grading
    RSpec.describe Grade do
      # A chord at the nut and one past the twelfth fret, again and again. Neither can be
      # played anywhere else.
      def leaping(gap, chords: [[41, 48, 53], [74, 78, 81]])
        notes = Array.new(16) do |index|
          start = index * gap
          chords[index % 2].map { |pitch| [start, start + gap, pitch] }
        end

        tab_of(notes.flatten(1), octaves: false).grade
      end

      it "makes jumping between chords much harder in a hurry" do
        slow, fast = [96, 24].map { |gap| leaping(gap).jumps }
        expect(slow).to be > 0
        expect(fast).to be > 8 * slow
      end

      it "doesn't charge a single finger for jumping" do
        expect(leaping(24, chords: [[41], [81]]).jumps).to eq(0)
      end

      it "doesn't let one awful measure decide what a piece gets" do
        easy = Array.new(24) { |bar| [bar * BAR, (bar + 1) * BAR, 57 + bar % 3] }
        awful = Array.new(16) { |index|
          [[41, 48, 53], [74, 78, 81]][index % 2].map { |pitch|
            [12 * BAR + index * 12, 12 * BAR + index * 12 + 12, pitch]
          }
        }
        plain = tab_of(easy, octaves: false).grade
        kept = easy.reject { |start, _, _| start == 12 * BAR }
        spoiled = tab_of((kept + awful.flatten(1)).sort, octaves: false).grade
        expect(spoiled.measures.max).to be > 50
        expect(spoiled.strain).to be_between(plain.strain, plain.strain + 2)
      end

      it "goes on counting past the top level, slower and slower" do
        loads = [Grade::BEND, 12.0, 100.0, 1000.0].map { |load| Grade.bent(load) }
        expect(loads).to eq(loads.sort)
        expect(loads.first).to eq(Grade::BEND)
        expect(loads.last).to be < 20
        expect(leaping(12).level).to eq(10)
      end
    end
  end
end
