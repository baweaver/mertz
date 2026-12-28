# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe WithinGrade do
        # The first part of a long, busy piece is as hard as all of it, only shorter.
        let(:full) { version(2) }

        # A tune over a bass, with this many notes to each beat between them, in some of the beats of a measure.
        def version(between, measures: 40, beats: 0..3)
          random = Random.new(1)
          notes = (0...measures * 4).flat_map { |beat|
            at = beat * BEAT
            inner = (0...(beats.cover?(beat % 4) ? between : 0)).map { |one|
              [at + one * 24, at + one * 24 + 24, 55 + random.rand(9)]
            }
            [[at, at + 48, 40 + random.rand(9)], [at, at + 48, 67 + random.rand(9)], *inner].uniq { |start, _, pitch|
              [start, pitch]
            }
          }
          tab_of(notes)
        end

        it "takes the fullest version under Grade 8" do
          expect(Grading::Abrsm.estimate(full)).to(be >= described_class::HARDEST)
          short = [version(1, measures: 12), version(0, measures: 12)]
          allow_any = -> (tab) { described_class.new(tab, most: 3.0) { |_, on_beats| short[on_beats ? 1 : 0] } }
          expect(allow_any.call(short.first).call).to(equal(short.first))
        end

        it "would rather have an accompaniment on the beats than one with holes in it" do
          whole, holes, even = version(2, measures: 12), version(2, measures: 12, beats: 0..1), version(0, measures: 12)
          found = described_class.new(whole, most: 9.0) { |_, on_beats| on_beats ? even : holes }.call
          expect(found).to(equal(even))
        end

        it "stays below another grade if it is asked to" do
          fuller, less = version(1, measures: 12), version(0, measures: 12)
          low = (Grading::Abrsm.estimate(fuller) + Grading::Abrsm.estimate(less)) / 2 + described_class::FINISH
          found = [{}, {hardest: low}].map { |how|
            described_class.new(fuller, most: 3.0, **how) { |_, on_beats| on_beats ? less : fuller }.call
          }
          expect(found).to(match([equal(fuller), equal(less)]))
        end

        it "takes the rhythm from a passage before it takes the rest from the hand" do
          whole, thin, even = version(2, measures: 12), version(1, measures: 12), version(0, measures: 12)
          make = -> (_, on_beats, least) { on_beats ? even : least.zero? ? whole : thin }
          grade = described_class.new(whole, most: 9.0, &make)
          allow(grade).to(receive_messages(same_piece?: true, holes?: false))
          allow(Settling).to(receive(:needed?)) { |tab| !tab.equal?(even) }
          expect(grade.call).to(equal(even))
        end

        it "leaves a little for what the finish adds" do
          grade = described_class.new(full, most: 9.0) { full }
          allow(Grading::Abrsm).to(receive(:estimate).and_return(8.4, 8.48))
          expect([grade.within?(version(0, measures: 2)), grade.within?(version(1, measures: 2))]).to(eq([true, false]))
        end

        it "thins out every chord before it takes the running notes away" do
          whole, thin, even = version(2), version(1, measures: 12), version(0, measures: 12)
          make = -> (_, on_beats, least) { on_beats ? even : least == Shedding::DOUBLINGS ? thin : whole }
          tab = described_class.new(whole, most: 9.0, &make)
          allow(tab).to(receive_messages(same_piece?: true, holes?: false))
          expect(tab.call).to(equal(thin))
        end

        it "would rather have less than a passage that no hand gets through" do
          fuller, calm = version(1, measures: 12), version(0, measures: 12)
          allow(Settling).to(receive(:needed?)) { |tab| tab.equal?(fuller) }
          found = described_class.new(fuller, most: 3.0) { |_, on_beats, _| on_beats ? calm : fuller }.call
          expect(found).to(equal(calm))
        end

        it "would rather be too hard than another piece" do
          bare = tab_of((0...160).map { |beat| [beat * BEAT, beat * BEAT + BEAT, 67 + beat % 5] })
          found = described_class.new(full, most: 5.0) { |ceiling, _| ceiling > 4.4 ? full : bare }.call
          expect(found).to(equal(full))
        end
      end
    end
  end
end
