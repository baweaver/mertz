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

    RSpec.describe Learning do
      # Each measure is a list of [string, fret], one to a beat.
      def tab(*measures)
        exact = measures
          .each_with_index
          .flat_map { |measure, bar|
            measure.each_with_index.map { |place, beat| [bar * BAR + beat * BEAT, [place]] }
          }
          .to_h
        notes = exact.map { |tick, ((string, fret))|
          [tick, tick + BEAT, TabHelpers::STANDARD[string] + fret]
        }
        converter = Converter.new(blank_song.with(tracks: [notes]), title: "x", octaves: false)
        converter.tab(tuning: "standard", constraints: Constraints.new(exact:))
      end

      def learned(*measures) = Learning.new(tab(*measures)).notes

      # Four notes that no one grip covers, and that aren't a scale.
      let(:tune) { [[4, 1], [4, 6], [4, 3], [5, 3]] }

      it "counts a repeat only once" do
        expect(learned(tune, tune, tune)).to eq(learned(tune))
      end

      it "counts a small change and the same shape moved for little" do
        changed = [[4, 1], [4, 6], [4, 3], [5, 5]]
        up = tune.map { |string, fret| [string, fret + 2] }
        across = tune.map { |string, fret| [string - 1, fret] }
        other = [[3, 5], [5, 8], [3, 9], [4, 5]]
        once = learned(tune)
        [changed, up, across].each do |measure|
          expect(learned(tune, measure)).to be_between(once, 1.5 * once).exclusive
        end

        expect(learned(tune, other)).to be > 1.7 * once
      end

      it "counts an arpeggio as its grip, and a scale for less than its notes" do
        arpeggio = [[1, 3], [2, 2], [4, 1], [2, 2]]
        scale = [[4, 1], [4, 3], [4, 5], [4, 6]]
        expect(learned(arpeggio)).to be < learned(tune)
        expect(learned(scale)).to be < learned(tune)
      end
    end

    RSpec.describe Patterns do
      it "makes an arpeggio easier than a tune that jumps about as fast" do
        fast = -> (pitches) {
          notes = Array.new(32) { |index|
            [index * EIGHTH / 2, (index + 1) * EIGHTH / 2, pitches[index % pitches.size]]
          }
          tab_of(notes, octaves: false)
        }
        arpeggio, tune = fast[[48, 52, 55, 60]], fast[[60, 67, 62, 71, 57]]
        expect(Patterns.flowing(arpeggio.steps).size).to be > Patterns.flowing(tune.steps).size
        expect(arpeggio.grade.strain).to be < tune.grade.strain
      end
    end

    RSpec.describe Abrsm do
      it "says less for a short piece than for a long one" do
        line = -> (count) {
          notes = Array.new(count) { |beat|
            [beat * BEAT, (beat + 1) * BEAT, 55 + (beat * beat * 7 + beat / 4) % 17]
          }
          tab_of(notes, octaves: false)
        }
        expect(Abrsm.name(line[8])).to eq("about ABRSM Grade 1")
        expect(Abrsm.estimate(line[400])).to be > Abrsm.estimate(line[8]) + 2
        expect(Abrsm.accidentals(line[40])).to be_between(0, 1)
      end

      it "rises more slowly past Grade 7" do
        expect(Abrsm.bent(6.0)).to eq(6.0)
        expect(Abrsm.bent(12.0)).to be_between(9.0, 10.5)
        expect(Abrsm.unbent(Abrsm.bent(12.0))).to be_within(0.001).of(12.0)
      end
    end
  end
end
