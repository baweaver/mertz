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
        let(:hands) { TwoHands.new(SCORE.call(self), right: [1], left: [2]) }

        it "turns places into ticks and back" do
          expect(hands.tick_at("3.1.5")).to eq(2 * BAR + EIGHTH)
          expect(hands.place_of(2 * BAR + EIGHTH)).to eq("3.1.5")
          expect(hands.place_of(BAR)).to eq("2.1")
        end

        it "says which measure or track isn't there" do
          expect { hands.tick_at("9.1") }.to raise_error(Error, /no measure 9/)
          expect { TwoHands.new(SCORE.call(self), right: [7], left: [2]) }
            .to raise_error(Error, /no track 7/)
        end
      end

      RSpec.describe TwoHands, "in other rhythms" do
        def hands(right, left, meter: [4, 4], pickup: 0)
          song = blank_song.with(tracks: [right, left], meters: [[0, *meter]]).with_pickup(pickup)
          TwoHands.new(song, right: [0], left: [1])
        end

        def run(length, count: BAR / length) = Array.new(count) { |at| [at * length, (at + 1) * length, 60 + at % 3] }

        it "puts both hands on one grid" do
          found = hands(run(16), run(6))
          expect((found.right.keys + found.left.keys).group_by { |tick| tick / BEAT }.values).to(
            all(satisfy { |ticks| [4, 6].any? { |grid| ticks.all? { |tick| (tick % grid).zero? } } })
          )
        end

        it "has two beats in 6/8" do
          found = hands(run(EIGHTH, count: 6), run(72, count: 2), meter: [6, 8])
          expect(found.ticks.select { |tick| found.on_beat?(tick) }).to eq([0, 72])
          expect([0, 48, 72].map { |tick| found.beat_after(tick) }).to eq([72, 72, 144])
        end

        it "counts from the barline after a pickup" do
          found = hands(run(EIGHTH, count: 9), run(EIGHTH, count: 1), pickup: 0.5)
          expect(found.ticks.select { |tick| found.on_beat?(tick) }).to eq([0, 24, 72, 120, 168])
        end
      end

      RSpec.describe Voicer do
        it "has a note once, though it is in the chord and the bell under it" do
          section = Section.new(from: "1.1", texture: "chords", bpm: 60.0)
          moment = Voicer.new(tuning: Guitar::Fretboard.parse_tuning("standard"), transpose: 0).moment(
            0,
            above: [57, 60, 64],
            below: [33, 45],
            section:,
            on_beat: true
          )
          expect(moment.voicings.map(&:pitches)).to include(include(45))
          expect(moment.voicings.map(&:pitches)).to all(satisfy { |pitches| pitches.uniq == pitches })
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

        it "starts with the pickup that the plan has" do
          tab = arrange("#{PLAN.sub("1.1", "0.1").sub("3.1", "3.1")}pickup: 2\n")
          expect(tab.measures.first(2).map { |measure| [measure.number, measure.length] }).to eq([[0, HALF], [1, BAR]])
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

        it "is what a piece of chords over low bells is arranged by" do
          maker = Maker.new(Source.new(title: "study", song: SCORE.call(self)))
          expect([maker.tab.result.tuning, maker.tab.result.transpose]).to eq(["drop-d", 1])
          expect(maker.draft).to include("sections:")
        end

        it "keeps the tune in its octave through a ritardando" do
          tune = Array.new(64) { |at| [at * BEAT, (at + 1) * BEAT, [10, 50].include?(at) ? 81 : 67 + at % 3] }
          bass = Array.new(16) { |at| [at * BAR, (at + 1) * BAR, 40] }
          slower = [[0.0, 90.0], [30.0 * BEAT, 80.0], [32.0 * BEAT, 70.0], [34.0 * BEAT, 90.0]]
          song = blank_song.with(tracks: [tune, bass], tempos: slower)
          sections = Plan.parse(PlanDraft.new(song, title: "study", transpose: 0).to_s).sections
          expect(sections.map(&:bpm)).to eq([90, 80, 70, 90])
          expect(sections.map(&:octave).uniq).to eq([-1])
        end

        # Phrases of eight notes with a rest after each, the second half of them an octave higher.
        it "has another draft that comes down only where the tune is high" do
          tune = Array.new(64) { |at|
            [at * BEAT, at * BEAT + (at % 8 == 7 ? EIGHTH : BEAT), (at < 32 ? 67 : 79) + at % 3]
          }
          song = blank_song.with(tracks: [tune, Array.new(16) { |at| [at * BAR, (at + 1) * BAR, 40] }])
          draft = PlanDraft.new(song, title: "study", transpose: 0)
          octaves = [draft.to_s, draft.by_phrase].map { |text| Plan.parse(text).sections.map(&:octave) }
          expect(octaves).to eq([[-1], [0, -1]])
          expect(draft.like?(Plan.parse(draft.by_phrase))).to be(true)
        end

        # A tune of 40 quarter notes with some that are so high that one octave down is still past the easy frets.
        def octave_with(high:, pitch: 91)
          tune = Array.new(40) { |at| [at * BEAT, (at + 1) * BEAT, at >= 40 - high ? pitch : 74 + at % 3] }
          bass = Array.new(10) { |at| [at * BAR, (at + 1) * BAR, 40] }
          song = blank_song.with(tracks: [tune, bass])
          Plan.parse(PlanDraft.new(song, title: "study", transpose: 0).to_s).sections.map(&:octave)
        end

        it "doesn't take the tune down two octaves for a few high notes" do
          expect([octave_with(high: 4), octave_with(high: 5)]).to eq([[-1], [-2]])
        end

        it "takes it down for a single one that is past the last fret" do
          expect(octave_with(high: 1, pitch: 97)).to eq([-2])
        end

        it "leaves out a dynamic that comes after the last note" do
          song = SCORE.call(self)
          late = song.with(dynamics: song.tracks.map { [[0, "mf"], [99 * BAR, "p"]] })
          expect(Plan.parse(PlanDraft.new(late, title: "study").to_s).cues.map { |cue| cue["dynamic"] }).to eq(["mf"])
        end

        it "needs a score with two hands" do
          song = Songs::Midi.read(midi_of([[0, 48, 60]]))
          expect { PlanDraft.new(song, title: "one hand") }.to raise_error(Error, /own track/)
        end
      end
    end
  end
end
