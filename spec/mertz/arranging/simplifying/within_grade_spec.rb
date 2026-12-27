# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe WithinGrade do
        # The first part of a long, busy piece is as hard as all of it, only shorter.
        let(:full) { version(2) }

        # A tune over a bass, with this many notes to each beat between them.
        def version(between, measures: 40)
          random = Random.new(1)
          notes = (0...measures * 4).flat_map { |beat|
            at = beat * BEAT
            inner = (0...between).map { |one| [at + one * 24, at + one * 24 + 24, 55 + random.rand(9)] }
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

        it "would rather be too hard than another piece" do
          bare = tab_of((0...160).map { |beat| [beat * BEAT, beat * BEAT + BEAT, 67 + beat % 5] })
          found = described_class.new(full, most: 5.0) { |ceiling, _| ceiling > 4.4 ? full : bare }.call
          expect(found).to(equal(full))
        end
      end
    end
  end
end
