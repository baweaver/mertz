# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Steady do
      # The same measure three times, played in another place the second time.
      let(:tab) do
        figure = [60, 59, 60, 57].each_with_index.map { |pitch, beat| [beat * BEAT, pitch] }
        notes = Array.new(3) { |bar|
          figure.map { |tick, pitch| [bar * BAR + tick, bar * BAR + tick + BEAT, pitch] }
        }
        song = blank_song.with(tracks: [notes.flatten(1)])
        elsewhere = {BAR => [[3, 5]], BAR + BEAT => [[3, 4]]}
        converter = Converter.new(song, title: "x", octaves: false)
        converter.tab(tuning: "standard", constraints: Constraints.new(exact: elsewhere))
      end

      def places(tab, bar)
        steps = tab.steps.select { |step| step.tick / BAR == bar }
        steps.map { |step| Steady.places(step) }
      end

      it "plays a figure that comes back the same way" do
        expect(places(tab, 1)).not_to eq(places(tab, 0))
        steady = Steady.of(tab)
        expect(places(steady, 1)).to eq(places(steady, 0))
        expect(steady.spans).to eq(tab.spans)
      end
    end

    RSpec.describe Spikes do
      it "says where a tab suddenly gets harder" do
        leap = [[41, 48, 53], [74, 78, 81]]
        notes = Array.new(20) { |bar|
          next [[bar * BAR, (bar + 1) * BAR, 57]] unless (10..12).cover?(bar)

          Array
            .new(16) { |index|
              leap[index % 2].map { |pitch| [bar * BAR + index * 12, bar * BAR + index * 12 + 12, pitch] }
            }
            .flatten(1)
        }
        spikes = Spikes.of(tab_of(notes.flatten(1), octaves: false))
        expect(spikes.places.size).to eq(1)
        expect(spikes.places.first).to cover(11..13)
        expect(spikes.to_s_or_nil).to match(/Jumps from difficulty \d+ to \d+ at measures/)
      end

      it "says nothing of an even one" do
        even = Array.new(8) { |bar| [bar * BAR, (bar + 1) * BAR, 57 + bar % 2] }
        expect(Spikes.of(tab_of(even)).to_s_or_nil).to be_nil
      end
    end

    RSpec.describe Segments do
      it "finds the part between two that are too hard" do
        leap = [[41, 48, 53], [74, 78, 81]]
        notes = Array.new(20) { |bar|
          next [[bar * BAR, (bar + 1) * BAR, 57]] if (4..15).cover?(bar)

          Array
            .new(16) { |index|
              leap[index % 2].map { |pitch| [bar * BAR + index * 12, bar * BAR + index * 12 + 12, pitch] }
            }
            .flatten(1)
        }
        parts = Segments.new(tab_of(notes.flatten(1), octaves: false)).call
        # The last leap runs into measure 5.
        expect(parts.keys).to eq([6..16])
        expect(parts.values.first.measures.size).to eq(11)
      end
    end

    RSpec.describe Abrsm do
      # Measures of four notes. Each number stands for a different one.
      def piece(*figures)
        notes = figures.each_with_index.flat_map { |figure, bar|
          Array.new(4) { |beat|
            start = bar * BAR + beat * BEAT
            [start, start + BEAT, 57 + (figure * (beat + 1)) % 12]
          }
        }
        tab_of(notes, octaves: false)
      end

      it "counts what there is to learn, and a repeat only once" do
        expect(Abrsm.material(piece(1, 2, 3))).to eq(12)
        expect(Abrsm.material(piece(1, 2, 3, 1, 2, 3, 1))).to eq(12)
      end

      it "says less for a short piece than for a long one" do
        long = Array.new(60) { |bar| bar % 11 + 1 }
        expect(Abrsm.name(piece(1, 2))).to eq("about ABRSM Grade 1")
        expect(Abrsm.accidentals(piece(1, 2))).to be_between(0, 1)
        expect(Abrsm.estimate(piece(*long))).to be > Abrsm.estimate(piece(1, 2))
      end
    end
  end
end
