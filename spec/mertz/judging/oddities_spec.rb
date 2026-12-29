# typed: false
# frozen_string_literal: true

module Mertz
  module Judging
    RSpec.describe Oddities do
      # Ticks of an eighth note, which last half a second here.
      let(:eighth) { EIGHTH }
      let(:scale) { [60, 62, 64, 65, 67, 65, 64, 62] }

      # Notes are [tick, pitch, length], and the highest at each tick is the tune.
      def moments(notes, seconds: 0.5)
        measures = Songs::Measure.count([[0, 4, 4]], finish: notes.map(&:first).max + 1)
        notes.group_by(&:first).sort.map do |tick, together|
          top = together.map { |note| note[1] }.max
          struck = together.map { |_, pitch, length|
            Oddities::Note.new(pitch:, stop: tick + (length || EIGHTH), tune: pitch == top)
          }
          measure = measures.find { |one| one.include?(tick) }
          Oddities::Moment.new(tick:, seconds: tick * seconds / EIGHTH, measure:, notes: struck)
        end
      end

      # A scale up and down, an eighth note at a time.
      def calm(count: 64) = Array.new(count) { |index| [index * eighth, scale[index % 8]] }
      def odd(notes, witness: nil) = described_class.new(moments(notes), witness:).call.map { |one|
        [one.kind, one.tick]
      }

      # Says that a recording has every note but some, and goes on everywhere.
      def recording(missing: [], starts: 5)
        Class
          .new {
            include(Oddities::Knowing)
            define_method(:there?) { |_, pitch:| !missing.include?(pitch) }
            define_method(:starts_between) { |_, _| starts }
          }
          .new
      end

      it "has nothing to say about a scale" do
        expect(odd(calm)).to(be_empty)
      end

      it "finds a stutter, and lets a repeated accompaniment be" do
        stutter = [*calm, [20 * eighth + 6, scale[4]]]
        expect(odd(stutter)).to(include([:stutter, 20 * eighth + 6]))
        chords = Array.new(64) { |index| [index * eighth, [48, 55, 52, 55][index / 8 % 4]] }
        expect(odd(chords).map(&:first)).not_to(include(:stutter))
      end

      it "finds sudden quick notes, but not a run that goes somewhere" do
        burst = [70, 58, 69].each_with_index.map { |pitch, index| [20 * eighth + 6 * (index + 1), pitch] }
        expect(odd([*calm, *burst]).map(&:first)).to(include(:burst))
        up = calm.map { |tick, pitch| [tick, tick == 25 * eighth ? 72 : pitch] }
        run = [64, 67, 71].each_with_index.map { |pitch, index| [24 * eighth + 6 * (index + 1), pitch] }
        expect(odd([*up, *run]).map(&:first)).not_to(include(:burst))
      end

      it "finds dead space, but not where the recording rests too" do
        hole = calm.reject { |tick, _| tick.between?(33 * eighth, 37 * eighth) }
        expect(odd(hole, witness: recording)).to(include([:dead_space, 32 * eighth]))
        expect(odd(hole, witness: recording(starts: 0))).to(be_empty)
      end

      it "finds a note outside the key, and one in it that the recording doesn't have" do
        wrong = calm.map { |tick, pitch| [tick, tick == 20 * eighth ? 70 : pitch] }
        expect(odd([*wrong, [20 * eighth, 59]])).to(include([:stranger, 20 * eighth]))
        extra = [*calm, [20 * eighth, 57]]
        expect(odd(extra)).to(be_empty)
        expect(odd(extra, witness: recording(missing: [57]))).to(include([:stranger, 20 * eighth]))
      end

      it "finds a note of the tune in the wrong octave" do
        jump = calm.map { |tick, pitch| tick == 20 * eighth ? [tick, pitch + 12] : [tick, pitch] }
        expect(odd(jump)).to(include([:hop, 20 * eighth]))
      end

      it "finds hops all through a smooth passage" do
        hopping = Array.new(64) { |index| [index * eighth, scale[index % 8] + (index.odd? ? 15 : 0) + index / 8 % 3] }
        expect(odd(hopping).map(&:first)).to(include(:hop))
      end

      it "finds two low notes that growl" do
        expect(odd([*calm, [16 * eighth, 40], [16 * eighth, 43]])).to(include([:mud, 16 * eighth]))
      end

      it "finds a passage that lurches, and lets a dotted rhythm be" do
        # From a thirty-second to a half note, in no order.
        random = Random.new(3)
        lengths = Array.new(24) { [6, 12, 24, 48, 96].sample(random:) }
        ticks = lengths.each_with_object([32 * eighth]) { |length, list| list << list.last + length }
        lurching = ticks.each_with_index.map { |tick, index| [tick, scale[index % 8]] }
        kinds = odd([*calm(count: 32), *lurching]).map(&:first)
        expect(kinds).to(include(:jagged))
        dotted = Array.new(64) { |index| [index / 2 * 48 + (index.odd? ? 36 : 0), scale[index % 8]] }
        expect(odd(dotted).map(&:first)).not_to(include(:jagged))
      end

      describe Oddities::Recurrence do
        # Measures 18 to 25 of Grieg's In the Hall of the Mountain King, an eighth note at a time, and the last four
        # again, one and two octaves higher.
        let(:grieg) do
          lines = [
            [47, 49, 50, 52, 54, 50, 54, nil],
            [53, 49, 53, nil, 52, 48, 52, nil],
            [47, 49, 50, 52, 54, 50, 54, 59],
            [57, 54, 50, 54, 57, nil, nil, nil],
            [59, 61, 62, 64, 66, 62, 66, nil],
            [65, 61, 65, nil, 64, 60, 64, nil],
            [59, 61, 62, 64, 66, 62, 66, 71],
            [66, 62, 66, 71, 59, nil, nil, nil]
          ]
          higher = [12, 24].flat_map { |by|
            lines[4, 3].push(lines[3].map { |pitch| pitch && pitch + 12 }).map { |line|
              line.map { |pitch| pitch && pitch + by }
            }
          }
          lines + higher
        end

        def struck(lines)
          lines.flat_map.with_index { |line, bar|
            line.each_with_index.filter_map { |pitch, place| [(bar * 8 + place) * eighth, pitch] if pitch }
          }
        end

        # What is said about the tune with some places changed: [measure, place] => pitch.
        def slips(changed = {}, **options)
          lines = grieg.map(&:dup)
          changed.each { |(bar, place), pitch| lines[bar - 1][place] = pitch }
          described_class.new(moments(struck(lines), seconds: 0.23), **options).call.map(&:to_s)
        end

        it "has nothing to say about Grieg, who ends the second line in another way" do
          expect(slips).to(be_empty)
        end

        it "finds a note that is missing, wrong, too many or late" do
          expect(slips({[1, 2] => nil})).to(eq(["bar 1: a missing note D3"]))
          expect(slips({[6, 1] => 59})).to(eq(["bar 6: a changed note B3"]))
          expect(slips({[10, 3] => 74})).to(eq(["bar 10: an extra note D5"]))
          expect(slips({[2, 2] => nil, [2, 3] => 53})).to(eq(["bar 2: a shifted note F3"]))
        end

        it "finds most of them where every measure has one" do
          changed = {
            [1, 5] => nil,
            [2, 1] => nil,
            [5, 6] => 55,
            [6, 3] => 47,
            [9, 1] => nil,
            [10, 6] => nil,
            [13, 3] => 47
          }
          expect(slips(changed).size).to(be >= 5)
        end

        it "leaves what differs in more than one place, and what comes back, to the composer" do
          expect(slips({[5, 1] => 62, [5, 5] => 64})).to(be_empty)
          expect(slips({[5, 5] => 64, [13, 5] => 88})).to(be_empty)
        end

        it "asks the recording if there is one" do
          expect(slips({[1, 2] => nil}, witness: recording)).to(be_empty)
        end

        it "vouches for a note outside the key that comes back" do
          again = described_class.new(moments(struck(grieg)))
          at = -> (bar, pitch) {
            tick = (bar - 1) * 8 * eighth
            Oddity.new(kind: :stranger, measure: bar, last_measure: bar, tick:, stop: tick + 1, pitch:, sure: 0.6)
          }
          expect([at.call(2, 53), at.call(2, 55), at.call(8, 66)].map { |one| again.vouched?(one) }).to(
            eq([true, false, false])
          )
        end
      end

      it "says where it is" do
        found = described_class.new(moments([*calm, [16 * eighth, 40], [16 * eighth, 43]])).call
        expect(found.map(&:to_s)).to(eq(["bar 3: a muddy chord"]))
      end
    end
  end
end
