# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      # Two measures of chords in C sharp minor over low octaves, then two of arpeggios.
      SCORE = lambda do |helpers|
        bells = [[25, 37], [33, 45], [32, 44], [25, 37]].each_with_index.flat_map { |pitches, half|
          pitches.map { |pitch| [half * HALF, half * HALF + BEAT, pitch] }
        }
        chords = [[61, 64, 68], [61, 66, 69], [60, 63, 68], [61, 64, 73]]
          .each_with_index
          .flat_map { |pitches, half|
            pitches.map { |pitch| [half * HALF + BEAT, (half + 1) * HALF, pitch] }
          }
        broken = [76, 68, 73, 68].cycle.first(16).each_with_index.map { |pitch, index|
          [2 * BAR + index * EIGHTH, 2 * BAR + (index + 1) * EIGHTH, pitch]
        }
        bass = [37, 45, 44, 37].each_with_index.map { |pitch, half|
          [2 * BAR + half * HALF, 2 * BAR + (half + 1) * HALF, pitch]
        }
        Songs::Midi.read(helpers.midi_file(chords + broken, bells + bass, meter: [4, 2]))
      end

      PLAN = <<~TEXT
        tuning: drop-d
        transpose: 1
        right: [1]
        left: [2]
        sections:
          - {from: 1.1, texture: chords, octave: 0, notes: 3, bpm: 60}
          - {from: 3.1, texture: arpeggio, octave: 0, notes: 3, bpm: 90}
        cues:
          - {at: 3.1, dynamic: mf, words: Agitato}
      TEXT

      RSpec.describe Plan do
        it "reads every setting" do
          plan = Plan.parse(PLAN)
          expect([plan.tuning, plan.transpose, plan.right]).to eq(["drop-d", 1, [1]])
          expect(plan.sections.map(&:from)).to eq(["1.1", "3.1"])
          expect(plan.sections.last.bpm).to eq(90.0)
        end

        {
          "tunning: standard" => /no setting called tunning/,
          "right: [1]" => /left, sections is missing/,
          "just words" => /list of settings/,
          "right: [1" => /can't read the plan/,
          PLAN.sub("arpeggio", "waltz") => /chords, arpeggio, toccata/,
          PLAN.sub("notes: 3", "notes: many") => /notes/,
          PLAN.sub("bpm: 60", "bpm: 0") => /bpm has to be more than 0/,
          "difficulty: 40\n#{PLAN}" => /difficulty goes from 1 to 10/,
          "pickup: -1\n#{PLAN}" => /pickup can't be less than 0/
        }.each do |text, problem|
          it "explains what is wrong with #{text.lines.first.strip.inspect}, #{problem.source}" do
            expect { Plan.parse(text) }.to raise_error(Error, problem)
          end
        end
      end

      RSpec.describe PlanDraft do
        it "keeps to the tuning and the key that it is given" do
          draft = PlanDraft.new(SCORE.(self), title: "x", tuning: "standard", transpose: -3).to_s
          expect(Plan.parse(draft).then { |plan| [plan.tuning, plan.transpose] }).to eq(["standard", -3])
        end
      end

      RSpec.describe TwoHands do
        let(:hands) { TwoHands.new(SCORE.call(self), right: [1], left: [2], pickup: 0.0) }

        it "turns places into ticks and back" do
          expect(hands.tick_at("3.1.5")).to eq(2 * BAR + EIGHTH)
          expect(hands.place_of(2 * BAR + EIGHTH)).to eq("3.1.5")
          expect(hands.place_of(BAR)).to eq("2.1")
        end

        it "says which measure or track isn't there" do
          expect { hands.tick_at("9.1") }.to raise_error(Error, /no measure 9/)
          expect { TwoHands.new(SCORE.call(self), right: [7], left: [2], pickup: 0.0) }
            .to raise_error(Error, /no track 7/)
        end
      end

      RSpec.describe Arranger do
        def arrange(text = PLAN)
          Arranger.new(SCORE.call(self), plan: Plan.parse(text), title: "study").call
        end

        def names(pitches) = pitches.map { |pitch| Theory::Semitones.note_name(pitch) }

        it "keeps every note of the tune on top" do
          tab = arrange
          tops = tab.steps.to_h { |step| [step.tick, step.shape.pitches.max] }
          expect(tab.markings.lead).not_to be_empty
          expect(tab.markings.lead).to eq(tops.slice(*tab.markings.lead.keys))
        end

        it "turns the bells into single notes, and lets them ring" do
          bells = arrange.steps.select { |step| step.tick < 2 * BAR && step.tick % HALF == 0 }
          expect(bells.flat_map { |step| names(step.shape.pitches) }).to eq(%w[D2 A#2 A2 D2])
          expect(bells.first.ends.values).to eq([HALF])
        end

        it "strikes a loud bell in three octaves" do
          loud = arrange(PLAN.sub("notes: 3, bpm: 60", "notes: 3, full: true, bpm: 60"))
          expect(names(loud.steps.first.shape.pitches)).to eq(%w[D2 D3 D4])
        end

        it "adds no note that isn't in the score" do
          score = SCORE.call(self).notes.map { |_, _, pitch| (pitch + 1) % OCTAVE }.uniq
          played = arrange.steps.flat_map { |step| step.shape.pitches }
          expect(played.map { |pitch| pitch % OCTAVE }.uniq - score).to be_empty
        end

        it "moves the tune by octaves where the plan says so" do
          low = arrange(PLAN.sub("arpeggio, octave: 0", "arpeggio, octave: -1"))
          difference = arrange.markings.lead.map { |tick, pitch| pitch - low.markings.lead[tick] }
          expect(difference.uniq).to contain_exactly(0, OCTAVE)
        end

        it "takes a chord for a bell where the plan says so" do
          tab = arrange("#{PLAN}bells: [1.2]\n")
          expect(tab.steps[1].shape.pitches.size).to eq(1)
        end

        it "changes tempo with the sections" do
          clock = arrange.clock
          expect(clock.seconds_at(2 * BAR)).to be_within(0.01).of(8)
          expect(
            clock.seconds_at(3 * BAR) - clock.seconds_at(2 * BAR)
          )
            .to be_within(0.01).of(8 / 3.0)
        end

        it "speeds up or slows down through a section" do
          tab = arrange(PLAN.sub("bpm: 60", "bpm: 60, bpm_at_end: 40"))
          expect(tab.clock.tempos.map(&:last)).to include(60.0, 90.0)
          expect(tab.clock.tempos.map(&:last).min).to be_between(40, 42)
          expect(tab.markings.cues.map(&:words)).to eq(["rit.", "Agitato"])
        end

        it "always gives the same tab" do
          expect(arrange.musicxml).to eq(arrange.musicxml)
        end

        it "says where a plan asks for too much" do
          expect { arrange(PLAN.gsub("octave: 0", "octave: 1")) }
            .to raise_error(Error, /asks for at 2\.4.*another octave/)
        end

        it "wants the sections in order, from the start" do
          expect { arrange(PLAN.sub("from: 1.1", "from: 4.1")) }.to raise_error(Error, /in order/)
          expect { arrange(PLAN.sub("from: 1.1", "from: 2.1")) }
            .to raise_error(Error, /after the music/)
        end
      end

      RSpec.describe PlanDraft do
        let(:draft) { PlanDraft.new(SCORE.call(self), title: "study").to_s }

        it "finds the hands, and a key with open strings for the bass" do
          plan = Plan.parse(draft)
          expect([plan.right, plan.left]).to eq([[1], [2]])
          expect([plan.tuning, plan.transpose]).to eq(["drop-d", 1])
        end

        it "can be followed as it is" do
          tab = Arranger.new(SCORE.call(self), plan: Plan.parse(draft), title: "study").call
          expect(tab.steps.flat_map { |step| step.shape.frets }.max).to be <= Guitar::Hand::LAST_EASY_FRET
        end

        it "needs a score with two hands" do
          song = Songs::Midi.read(midi_of([[0, 48, 60]]))
          expect { PlanDraft.new(song, title: "one hand") }.to raise_error(Error, /own track/)
        end
      end
    end
  end
end
