# typed: false
# frozen_string_literal: true

module Mertz
  module Judging
    module Heuristics
      # What each heuristic answers to music that is small enough to count by hand.
      RSpec.describe Heuristics do
        # One measure for each list of [place, pitch], all of it tune, in eighths.
        def bars(*list)
          moments = list.each_with_index.flat_map { |bar, index|
            measure = Songs::Measure.new(
              number: index + 1,
              start: index * 192,
              stop: index * 192 + 192,
              beats: 4,
              beat_type: 4
            )
            bar.map { |place, pitch|
              tick = measure.start + place
              notes = [Oddities::Note.new(pitch:, stop: tick + 24, tune: true)]
              Oddities::Moment.new(tick:, seconds: tick / 96.0, measure:, notes:)
            }
          }
          Heuristics::Bars.new(moments)
        end

        let(:one) { [[0, 60], [48, 64], [96, 67], [144, 64]] }
        let(:other) { [[0, 62], [24, 66], [72, 69], [120, 61]] }

        describe Heuristics::Bars do
          it "has each measure with its notes from the barline, and the tune in one line" do
            found = bars(one, other)
            expect(found.size).to(eq(2))
            expect(found.all.last.tune.first(2)).to(eq([[0, 24, 62], [24, 24, 66]]))
            expect(found.tune.first(2)).to(eq([[0, 60], [48, 64]]))
          end
        end

        describe Heuristics::SelfSimilarity do
          it "is 1 where every second measure is the same, and 0 where nothing comes back" do
            expect(described_class.new(bars(*[one, other] * 4)).answers.fetch(:auto_similarity)).to(eq(1.0))
            late = one.map { |place, pitch| [place + 12, pitch] }
            expect(described_class.new(bars(one, late)).answers.fetch(:auto_similarity)).to(eq(0.0))
          end

          it "takes the harmonic mean of how alike the places are and how much they cover" do
            # A measure that comes four times is perfectly alike, 3 in 4 times after the first, and covers 3 in 4.
            answer = described_class.new(bars(*[one] * 4)).answers.fetch(:short_structure)
            expect(answer).to(be_within(0.001).of(0.75))
          end
        end

        describe Heuristics::Motifs do
          it "counts the measures whose tune and rhythm come again" do
            up = one.map { |place, pitch| [place, pitch + 2] }
            answers = described_class
              .new(bars(one, up, other, other.map { |place, _| [place, 60 + place / 24] }))
              .answers
            expect(answers).to(eq(motifs_in_place: 0.5, tune_rhythms: 1.0))
          end
        end

        describe Heuristics::Compression do
          it "names a stretch that was there before only once" do
            again = described_class.new(bars(*[one] * 8)).answers.fetch(:compression)
            # 31 moves: three that are new, and the fourth. All the rest is one stretch.
            expect(again).to(be > Math.log2(31 / 6.0))
            expect(described_class.new(bars(other)).answers.fetch(:compression)).to(eq(0.0))
          end
        end

        describe Heuristics::Groove do
          it "is the share of 64 places where two measures agree" do
            expect(described_class.new(bars(one, one)).answers).to(eq(grooving_similarity: 1.0))
            # Both start on the first beat, and the other three notes of each are apart.
            expect(described_class.new(bars(one, other)).answers.fetch(:grooving_similarity)).to(eq(1 - 6 / 64.0))
          end
        end

        describe Heuristics::Harmonies do
          it "has no entropy with one note name, and two bits with four" do
            same = Array.new(4) { |at| [at * 48, 60] }
            four = Array.new(4) { |at| [at * 48, 60 + at] }
            expect(described_class.new(bars(same, same)).answers.fetch(:pitch_clarity)).to(eq(0.0))
            expect(described_class.new(bars(four, four)).answers.fetch(:pitch_clarity)).to(eq(-2.0))
          end

          it "looks at every four measures that follow each other" do
            note = -> (pitch) { Array.new(4) { |at| [at * 48, pitch] } }
            # Five measures: the first four have one name, and the last four have it three times and another once.
            answer = described_class.new(bars(*[note.call(60)] * 4, note.call(61))).answers.fetch(:key_clarity)
            expect(answer).to(be_within(1e-9).of((0.75 * Math.log2(0.75) + 0.25 * Math.log2(0.25)) / 2))
          end

          it "knows three chords in a row again" do
            chords = [[60, 64, 67], [65, 69, 72], [67, 71, 74]].map { |pitches|
              pitches.each_with_index.flat_map { |pitch, at| [[at * 24, pitch], [96 + at * 24, pitch]] }.sort
            }
            answer = -> (*list) { described_class.new(bars(*list)).answers.fetch(:familiar_chords) }
            expect(answer.call(*chords * 4)).to(be > 0.6)
            expect(answer.call(*chords)).to(eq(0.0))
          end
        end

        describe Heuristics::Proportions do
          it "is nearest to 0 when the second thing comes half as often as the first" do
            # Intervals of 1, 2 and 3 semitones, 12, 6 and 4 times. All notes are as long.
            moves = [1] * 12 + [2] * 6 + [3] * 4
            line = moves.each_with_index.reduce([30]) { |pitches, (move, _)| [*pitches, pitches.last + move] }
            ruled = line.each_slice(8).map { |pitches| pitches.each_with_index.map { |pitch, at| [at * 24, pitch] } }
            even = [1, 2, 3] * 7
            flat = even.reduce([30]) { |pitches, move| [*pitches, pitches.last + move] }
            flat = flat.each_slice(8).map { |pitches| pitches.each_with_index.map { |pitch, at| [at * 24, pitch] } }
            expect(described_class.new(bars(*ruled)).answers.fetch(:zipf)).to(
              be > described_class.new(bars(*flat)).answers.fetch(:zipf)
            )
          end
        end

        describe Heuristics::Expectation do
          it "has no surprise when there is only one thing that can come" do
            same = Array.new(8) { |at| [at * 24, 60] }
            expect(described_class.new(bars(same, same)).answers.fetch(:expectation)).to(be_within(1e-9).of(0))
          end

          it "isn't surprised by what always comes, and is by what never did" do
            same = Array.new(8) { |at| [at * 24, 60] }
            expect(described_class.new(bars(*[same] * 8)).answers.fetch(:expectation)).to(be > -0.3)
            random = Random.new(1)
            wild = Array.new(8) { Array.new(8) { |at| [at * 24, 40 + random.rand(40)] } }
            expect(described_class.new(bars(*wild)).answers.fetch(:expectation)).to(be < -3)
          end
        end

        describe Heuristics::Scales do
          it "is the share of the notes that the best scale has" do
            expect(described_class.new(bars(one, one)).answers).to(eq(scale_consistency: 1.0))
            chromatic = Array.new(12) { |at| [at * 12, 60 + at] }
            expect(described_class.new(bars(chromatic)).answers).to(eq(scale_consistency: 7 / 12.0))
          end
        end
      end
    end
  end
end
