# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Hand do
      it "holds an open C chord with three fingers" do
        shape = Hand.fitted.finger(places("x 3 2 0 1 0"))
        expect(shape.fingers.values.uniq.size).to eq(3)
        expect(Hand.fitted.grip(shape.places, fingers: shape.fingers, barre: shape.barre)).to eq(0)
      end

      it "can't stretch seven frets" do
        expect(Hand.fitted.finger(places("1 x x x x 8"))).to be_nil
      end
    end

    RSpec.describe Midi do
      it "survives a round trip" do
        notes = [[0, 48, 40], [0, 96, 64], [48, 96, 47]]
        expect(Midi.quantise(Midi.read(midi_of(notes)).notes).first).to eq(notes)
      end

      it "refuses other files" do
        expect { Midi.read("not midi") }.to raise_error(Error, /not a MIDI file/)
      end
    end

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

    RSpec.describe Converter do
      Fretboard::TUNINGS.each do |name, tuning|
        it "writes pitches that agree with string and fret in #{name} tuning" do
          notes = tuning.each_with_index.map { |pitch, index|
            [index * 48, index * 48 + 48, pitch + index]
          }
          tab = tab_of(notes, tuning: name)
          expect(read_back(tab).notes.map(&:midi).sort).to eq(notes.map(&:last).sort)

          document = REXML::Document.new(tab.musicxml)
          expect(
            document.get_elements("//note[pitch]").map { |note|
              note.elements["notations/technical/string"]
            }
          )
            .to(
              all(be_truthy)
            )
          written = document.get_elements("//staff-tuning").map { |line|
            "#{line.elements["tuning-step"].text}#{"#" if line.elements["tuning-alter"]}"
          }
          expect(written).to eq(tuning.map { |pitch| Arranging.note_name(pitch)[0..-2] })
        end
      end

      it "takes pinned measures and corrected notes" do
        tab = tab_of(
          [[0, 48, 50], [48, 96, 50], [192, 240, 67]],
          pins: {2 => 8},
          fixes: [Fix.new(measure: 1, from: "D3", to: "D#3", skip: 1)]
        )
        expect(tab.steps.flat_map { |step| step.shape.pitches }).to eq([50, 51, 67])
        expect(tab.steps.last.shape.frets).to eq([8])
      end

      it "keeps every octave when it is told to" do
        leap = [[0, 12, 41], [12, 24, 82], [24, 36, 41]]
        played = [true, false].map { |octaves|
          tab_of(leap, octaves:).steps.flat_map { |step| step.shape.pitches }
        }
        expect(played.first).not_to eq([41, 82, 41])
        expect(played.last).to eq([41, 82, 41])
      end

      it "moves the barlines for a pickup" do
        tab = tab_of([[0, 48, 64], [48, 240, 65]], pickup: 1)
        expect(tab.measures.map { |measure| [measure.number, measure.start, measure.stop] }).to(
          eq([[0, 0, 48], [1, 48, 240]])
        )
        expect(printed_measures(tab)).to eq([[0, true], [1, false]])
      end

      it "refuses a tuning it can't read" do
        expect { tab_of([[0, 48, 60]], tuning: "banjo") }.to raise_error(Error)
      end
    end

    RSpec.describe Rules do
      it "moves a wrong bass note to the chord" do
        # A minor, with A2 in the left hand
        held = [[0, 192, 57], [0, 192, 60], [0, 192, 64]]
        rules = Rules.new(
          reduction: Reduction.new(voice: [[0, 192, 64]], right: held, left: [[0, 192, 45]]),
          tuning: TabHelpers::STANDARD
        )
        draft = Draft.new(
          notes: [[0, 192, 47], [0, 192, 64]],
          melody: Set[[0, 64]],
          keep: Set[[0, 47]],
          soft: {}
        )
        rules.stay_in_harmony(draft)
        expect(draft.notes).to eq([[0, 192, 45], [0, 192, 64]])
        expect(draft.keep).to eq(Set[[0, 45]])
      end
    end

    RSpec.describe Tab do
      it "writes the notes it plays as MIDI" do
        notes = [[0, 48, 45], [48, 96, 60], [96, 144, 64]]
        expect(Midi.quantise(Midi.read(tab_of(notes).midi).notes).first).to eq(notes)
      end
    end

    RSpec.describe Rules do
      let(:left) { (0..3).map { |bar| [bar * BAR, (bar + 1) * BAR, OPEN_A] } }
      let(:right) {
        left.flat_map { |start, stop, _| [57, 60, 64].map { |pitch| [start, stop, pitch] } }
      }
      let(:voice) { [[0, 4 * BAR, 69]] }
      let(:rules) do
        reduction = Reduction.new(voice:, right:, left:, shift: 0, low_bars: [])
        Rules.new(reduction:, tuning: Mertz::Fretboard.parse_tuning("standard"))
      end

      it "moves a bass that isn't in the chord, and drops other strangers" do
        draft = Draft.new(notes: [[0, 48, 46], [0, 48, 58], [0, 48, 64]])
        expect(rules.stay_in_harmony(draft)).to eq("1 bass notes moved, 1 notes removed")
        expect(draft.notes.map(&:last)).to eq([45, 64])
      end

      it "frees the hand under a high tune" do
        draft = Draft.new(notes: [[0, 48, 48], [0, 48, 81]], melody: Set[[0, 81]])
        rules.open_bass(draft)
        expect(draft.notes.map(&:last)).to eq([45, 81])
      end
    end

    RSpec.describe Arranger do
      def arrange(midi, **options)
        Arranger.new(midi, title: "test song", rules: true, **options).call.tab
      end

      it "makes the same playable solo every time" do
        tab = arrange(song)
        expect(arrange(song).musicxml).to eq(tab.musicxml)
        in_folder do |folder|
          path = File.join(folder, "song.musicxml")
          File.write(path, tab.musicxml)
          expect(Audit.new(path).impossible).to be_empty
        end
      end

      # What is struck at a place such as 3.1, as frets from the low E.
      def frets_at(tab, measure:)
        step = tab.steps.find { |candidate| candidate.tick == (measure - 1) * BAR }
        frets = Array.new(6, "x")
        step.shape.places.each { |_, string, fret| frets[string] = fret.to_s }
        frets.join(" ")
      end

      it "plays a chord chosen by hand" do
        tab = arrange(song, edits: {"grips" => {"4.1" => "x 0 2 2 1 0"}})
        expect(frets_at(tab, measure: 4)).to eq("x 0 2 2 1 0")
      end

      it "says so when a chord chosen by hand changes the tune" do
        made = Arranger.new(song, title: "test", edits: {"grips" => {"4.1" => "x 0 2 2 1 0"}}).call
        expect(made.log).to include(/measure 4: tune note D4 becomes E4/)
      end

      it "tolls a bell where it is told to" do
        bell = {"from" => 7, "to" => 7, "beats" => [1, 3], "pitch" => LOW_E, "alone_from" => 7}
        tab = arrange(song, edits: {"bell" => bell})
        struck = tab.steps.select { |step| step.shape.pitches.include?(LOW_E) }.map(&:tick)
        expect(struck).to include(6 * BAR, 6 * BAR + HALF)
      end

      it "won't remove the tune" do
        expect { arrange(song, edits: {"remove" => ["3.1"]}) }.to raise_error(Error, /3.1.*tune/)
      end

      it "prints dynamics and words, and adds harmonics" do
        expression = {
          "cues" => [{"at" => 3.1, "dynamic" => "mf", "words" => "dolce"}],
          "harmonics" => [{"at" => 8.4, "pitch" => HIGH_E}]
        }
        page = arrange(song, expression:).musicxml
        expect(page).to include("<mf/>", "dolce", "<harmonic>")
      end

      it "keeps the introduction of a finished version" do
        in_folder do |folder|
          path = File.join(folder, "finished.musicxml")
          finished = arrange(song)
          File.write(path, finished.musicxml)
          again = arrange(song, intro_from: path)
          before = [finished, again].map { |tab|
            tab.steps.select { |step| step.tick < 2 * BAR }.map { |step| step.shape.pitches }
          }
          expect(before.last).to eq(before.first)
        end
      end

      it "says which songs it can't take" do
        expect { arrange(midi_file([[0, 48, 60]])) }.to raise_error(Error, /three tracks/)
        expect { arrange(song(meter: [3, 2])) }.to raise_error(Error, %r{4/4})
      end
    end
  end
end
