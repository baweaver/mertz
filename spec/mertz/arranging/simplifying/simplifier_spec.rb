# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Simplifier do
        # Eight measures of a tune over full chords that leap up and down the neck.
        def tab(bpm: 160.0)
          chords = [[40, 47, 52, 56, 59, 64], [45, 57, 61, 64, 69, 76]]
          notes = Array.new(32) { |beat|
            chords[beat % 2].map { |pitch| [beat * HALF, beat * HALF + HALF, pitch] }
          }
          lead = Array.new(32) { |beat| [beat * HALF, chords[beat % 2].max] }.to_h
          song = blank_song.with(tracks: [notes.flatten(1)], tempos: [[0.0, bpm]])
          Converter
            .new(song, title: "x", octaves: false)
            .tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
        end

        def notes_in(tab) = tab.steps.sum { |step| step.shape.pitches.size }

        it "gets under the ceiling, and further under a lower one" do
          expect(tab.level).to be > 6
          medium, easy = [6, 3].map { |ceiling| Simplifier.new(tab, ceiling:).call }
          expect(medium.level).to be <= 6
          expect(easy.level).to be <= 3
          expect(notes_in(easy)).to be < notes_in(tab)
          expect(notes_in(tab) - notes_in(easy)).to be >= easy.shed
        end

        it "keeps the tune, in some octave" do
          easy = Simplifier.new(tab, ceiling: 3).call
          names = -> (from) { from.markings.lead.to_h { |tick, pitch| [tick, pitch % 12] } }
          expect(names[easy]).to eq(names[tab])
          easy.markings.lead.each do |tick, pitch|
            expect(easy.steps.find { |step| step.tick == tick }.shape.pitches.max).to eq(pitch)
          end
        end

        it "lets the measures that matter most stay harder" do
          slow = tab(bpm: 60.0)
          plain = Simplifier.new(slow, ceiling: 2).call
          marked = Simplifier.new(slow, ceiling: 2, highlights: [7..10]).call
          inside = -> (from) {
            from.steps.select { |step| (7..10).cover?(from.measure_at(step.tick).number) }
          }
          count = -> (steps) { steps.sum { |step| step.shape.pitches.size } }
          expect(count[inside[marked]]).to be > count[inside[plain]]
          expect(Simplifier.new(slow, ceiling: 2, highlights: [7..10]).strain(marked).round).to be <= 2
        end

        it "leaves out what the hands have no time to get to, and not the tune" do
          quick = Array.new(16) { |at| at * BEAT }.flat_map { |start|
            [
              [start, start + 12, 76],
              [start, start + 12, 60],
              [start + 12, start + BEAT, 72],
              [start + 12, start + BEAT, 57]
            ]
          }
          song = blank_song.with(tracks: [quick], tempos: [[0.0, 120.0]])
          lead = quick.select { |_, _, pitch| pitch >= 72 }.to_h { |start, _, pitch| [start, pitch] }
          full = Converter
            .new(song, title: "x", octaves: false)
            .tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
          easy = Simplifier.new(full, ceiling: 10).call
          expect(Guitar::Haste.in(full.steps, clock: full.clock)).not_to be_empty
          expect(Guitar::Haste.in(easy.steps, clock: easy.clock)).to be_empty
          expect(easy.markings.lead.size).to eq(lead.size)
        end

        it "gives the hand a rest after everything else, since any new fingering could take it away" do
          given = T.let([], T::Array[Tabs::Tab])
          rested = tab(bpm: 60.0)
          allow(Settling).to receive(:new) { |one, **| given << one and instance_double(Settling, call: rested) }
          allow_any_instance_of(Shedding).to receive(:even).and_return(true)
          expect(Simplifier.new(tab, ceiling: 3).call).to equal(rested)
          expect(given).not_to be_empty
        end

        it "leaves a measure its bass that hardly moves, though its neighbors are too hard" do
          still = (4 * BEAT * 2)...(4 * BEAT * 3)
          full = tab
          notes = full.steps.reject { |step| still.cover?(step.tick) }.flat_map { |step|
            step.ends.map { |pitch, stop| [step.tick, stop, pitch] }
          }
          held = [
            [still.begin, still.begin + 3 * BEAT, 64],
            [still.begin, still.begin + 2 * BEAT, 43],
            [still.begin + 2 * BEAT, still.end, 48]
          ]
          song = blank_song.with(tracks: [(notes + held).sort], tempos: [[0.0, 160.0]])
          quiet = Converter.new(song, title: "x", octaves: false).tab(
            tuning: "standard",
            markings: Tabs::Markings.new(
              lead: full.markings.lead.reject { |tick, _| still.cover?(tick) }.merge(still.begin => 64)
            )
          )
          easy = Simplifier.new(quiet, ceiling: 3).call
          struck = easy.steps.select { |step| still.cover?(step.tick) }.flat_map { |step| step.ends.keys }
          expect(struck).to include(43, 48)
        end

        it "lands on fewer fingers after a jump, the lower the ceiling" do
          [[2, 1], [4, 2]].each do |ceiling, most|
            easy = Simplifier.new(tab, ceiling:).call
            hands = easy.steps.map { |step| step.shape.hand }
            landed = easy.steps.each_index.select { |index|
              index.positive? && hands[index] && hands[index - 1] && (hands[index] - hands[index - 1]).abs > 4
            }
            landed.each { |index| expect(easy.steps[index].shape.fingers.values.uniq.size).to be <= most }
          end
        end

        it "brings a phrase down as a whole, and leaves the twelfth fret alone" do
          # A phrase that climbs to fret 17, a rest, and one that stays at fret 12.
          phrases = [[0, [69, 72, 76, 81]], [2 * BAR, [69, 72, 74, 76]]]
          notes = phrases.flat_map { |from, pitches|
            pitches.each_with_index.map { |pitch, beat|
              [from + beat * BEAT, from + (beat + 1) * BEAT, pitch]
            }
          }
          lead = notes.to_h { |start, _, pitch| [start, pitch] }
          song = blank_song.with(tracks: [notes])
          high = Converter.new(song, title: "x", octaves: false)
          high = high.tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
          simplifier = Simplifier.new(high, ceiling: 4)
          lowered = simplifier.send(:shed, down: 0).markings.lead.values
          expect(lowered).to eq([57, 60, 64, 69, 69, 72, 74, 76])
        end

        # The tune that is left of a phrase, when eight measures near the nut follow it.
        def eased(phrase)
          low = Array.new(32) { |beat| [beat + 12, 60 + beat % 5] }
          beats = phrase.each_with_index.map { |pitch, beat| [beat, pitch] } + low
          notes = beats.map { |beat, pitch| [beat * BEAT, (beat + 1) * BEAT, pitch] }
          lead = notes.to_h { |start, _, pitch| [start, pitch] }
          converter = Converter.new(blank_song.with(tracks: [notes]), title: "x", octaves: false)
          tab = converter.tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
          easier = Simplifier.new(tab, ceiling: 4).call
          easier.markings.lead.values.first(phrase.size)
        end

        it "lets a few notes go up to fret 15, but not a whole phrase" do
          touching = [69, 72, 74, 76, 79, 76, 74, 72]
          staying = [77, 79, 77, 79, 77, 76, 77, 79]
          expect(eased(touching)).to eq(touching)
          expect(eased(staying)).to eq(staying.map { |pitch| pitch - 12 })
        end

        it "gives chords room, with fewer notes the lower the ceiling" do
          thick = [40, 43, 47, 52, 55, 59]
          notes = Array.new(8) { |bar| thick.map { |pitch| [bar * BAR, (bar + 1) * BAR, pitch] } }
          song = blank_song.with(tracks: [notes.flatten(1)])
          crowded = Converter.new(song, title: "x", octaves: false).tab(tuning: "standard")
          sizes = [10, 4, 2].map { |ceiling|
            Simplifier.new(crowded, ceiling:).call.steps.map { |step| step.shape.pitches.size }.max
          }
          expect(sizes).to eq(sizes.sort.reverse)
          expect(sizes.first).to be <= 5
          expect(sizes.last).to be <= 3
          Simplifier.new(crowded, ceiling: 4).call.steps.each do |step|
            step.shape.pitches.sort.each_cons(2) { |low, high| expect(high - low).to be >= 3 }
          end
        end

        it "leaves alone what is easy enough" do
          simple = tab_of(Array.new(8) { |beat| [beat * BEAT, (beat + 1) * BEAT, 60 + beat % 3] })
          expect(Simplifier.new(simple, ceiling: 4).call).to equal(simple)
        end

        it "only sheds where it is hard" do
          easy = Array.new(16) { |beat| [beat * BEAT, (beat + 1) * BEAT, 64] }
          easy += Array.new(4) { |bar| [bar * BAR, (bar + 1) * BAR, 40] }
          hard = tab.steps.first(16).flat_map { |step|
            step.ends.map { |pitch, stop| [step.tick + 4 * BAR, stop + 4 * BAR, pitch] }
          }
          song = blank_song.with(tracks: [easy + hard], tempos: [[0.0, 160.0]])
          mixed = Converter.new(song, title: "x", octaves: false).tab(tuning: "standard")
          shed = Simplifier.new(mixed, ceiling: 3).call
          opening = -> (from) { from.steps.select { |step| step.tick < 3 * BAR }.map { |step| step.shape.pitches } }
          expect(shed.shed).to be_positive
          expect(opening[shed]).to eq(opening[mixed])
        end

        it "says where it stays hard, and how much slower would do" do
          leaps = Array.new(32) { |beat| [beat * BEAT, (beat + 1) * BEAT, beat.even? ? 45 : 76] }
          lead = leaps.to_h { |start, _, pitch| [start, pitch] }
          song = blank_song.with(tracks: [leaps], tempos: [[0.0, 200.0]])
          fast = Converter
            .new(song, title: "x", octaves: false)
            .tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
          simplifier = Simplifier.new(fast, ceiling: 1)
          easier = simplifier.call
          expect(simplifier.under?(easier)).to be(false)
          slower = simplifier.tempo_for(easier)
          expect(slower).to be_nil.or be_between(0.5, 0.9)
        end

        it "keeps the note of a voice where there is room for only one" do
          chords = Array.new(8) { |at| [43, 57, 59, 67].map { |pitch| [at * 192, at * 192 + 192, pitch] } }.flatten(1)
          song = Songs::Midi::Song.new(tracks: [chords], tempos: [[0.0, 60.0]], meters: [[0, 4, 4]], keys: [[0.0, 0]])
          lead = Array.new(8) { |at| [at * 192, 67] }.to_h
          inside = [57, 59].map { |voice|
            tab = Converter
              .new(song, title: "voices", octaves: false)
              .tab(
                tuning: "standard",
                constraints: Guitar::Constraints.new(held: chords.to_set { |start, _, pitch| [start, pitch] }),
                markings: Tabs::Markings.new(lead:, lines: Array.new(8) { |at| [at * 192, voice] }.to_set)
              )
            Simplifier.new(tab, ceiling: 6).call.steps.flat_map { |step| step.shape.pitches & [57, 59] }.uniq
          }
          expect(inside).to(eq([[57], [59]]))
        end
      end
    end
  end
end
