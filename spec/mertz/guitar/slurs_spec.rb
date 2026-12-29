# typed: false
# frozen_string_literal: true

module Mertz
  module Guitar
    RSpec.describe Slurs do
      SIXTEENTH = BEAT / 4

      # Moments as [[string, fret], ...], a sixteenth apart, with the last of each in the tune. held has notes that go on
      # for a whole measure.
      def tab(*moments, bpm: 140, start: 0, held: [], lead: true)
        exact = moments.each_with_index.to_h { |places, index| [start + index * SIXTEENTH, places] }
        notes = exact.flat_map { |tick, places|
          places.map { |place|
            string, fret = place
            [tick, tick + (held.include?(place) ? BAR : SIXTEENTH), TabHelpers::STANDARD[string] + fret]
          }
        }
        tune = exact.transform_values { |places| TabHelpers::STANDARD[places.last[0]] + places.last[1] }
        song = Songs::Midi::Song.new(tracks: [notes], tempos: [[0.0, bpm.to_f]], meters: [[0, 4, 4]], keys: [[0.0, 0]])
        Arranging::Converter
          .new(song, title: "x", octaves: false)
          .tab(
            tuning: "standard",
            constraints: Guitar::Constraints.new(exact:),
            markings: Tabs::Markings.new(lead: lead ? tune : {})
          )
      end

      # Which moments are slurred, counted from 0.
      def slurred(...) = tab(...).then { |tab| places_of(tab.slurred) }
      def places_of(tab) = tab.markings.slurs.map { |tick, _| tick / SIXTEENTH }.sort

      it "slurs a quick step on one string, up or down, onto the weak sixteenths" do
        expect(slurred([[4, 1]], [[4, 3]], [[5, 0]], [[5, 1]])).to(eq([1, 3]))
        expect(slurred([[4, 3]], [[4, 1]], [[4, 3]], [[4, 1]], bpm: 120)).to(eq([1, 3]))
      end

      it "plucks what is slow, too quick for a finger, too far, or on another string" do
        expect(slurred([[4, 1]], [[4, 3]], bpm: 80)).to(be_empty)
        expect(slurred([[4, 1]], [[4, 3]], bpm: 200)).to(be_empty)
        expect(slurred([[4, 1]], [[4, 5]])).to(be_empty)
        expect(slurred([[4, 1]], [[5, 0]])).to(be_empty)
        expect(slurred([[4, 1]], [[4, 1]])).to(be_empty)
      end

      it "plucks where another voice is struck, and where a held note leaves no finger" do
        expect(slurred([[4, 1]], [[0, 0], [4, 3]])).to(be_empty)
        near, far = [0, 1], [0, 8]
        expect(slurred([near, [4, 1]], [[4, 3]], held: [near])).to(eq([1]))
        expect(slurred([far, [4, 7]], [[4, 5]], held: [far])).to(eq([1]))
        grip = [[0, 3], [1, 2], [2, 4]]
        expect(slurred([*grip, [4, 3]], [[4, 5]], held: grip)).to(be_empty)
      end

      it "never slurs more than three notes to a pluck" do
        chain = [[4, 1]], [[4, 2]], [[4, 3]], [[4, 4]]
        tab = tab(*chain, start: SIXTEENTH).slurred
        expect(places_of(tab).size).to(eq(2))
        # What has to be plucked comes too soon, and it still says so.
        expect(Haste.of(tab).size).to(eq(1))
        expect(Haste.in(tab.steps, clock: tab.clock).size).to(eq(3))
      end

      it "only slurs into a beat what can't be plucked in time" do
        expect(slurred([[4, 3]], [[4, 1]], start: 3 * SIXTEENTH)).to(be_empty)
        expect(slurred([[4, 1]], [[4, 3]], start: 3 * SIXTEENTH)).to(eq([4]))
      end

      it "leaves music without a known tune alone, but for the slurs that it came with" do
        plain = tab([[4, 1]], [[4, 3]], [[5, 0]], lead: false)
        expect(plain.slurred.markings.slurs).to(be_empty)
        strikes = [[SIXTEENTH, HIGH_E - 2], [2 * SIXTEENTH, HIGH_E]]
        fitting = described_class.fitting(plain.steps, slurs: strikes.to_set)
        expect(fitting).to(eq(strikes.first(1).to_set))
        expect(described_class.fitting(plain.steps, slurs: fitting, plain: Set[[0, OPEN_B + 1]])).to(be_empty)
      end

      it "takes two fingers in the order of the frets" do
        low = Hand::Shape.new(places: [[60, 4, 1]], cost: 0.0, fingers: {4 => 1})
        high = [1, 3].map { |finger| Hand::Shape.new(places: [[62, 4, 3]], cost: 0.0, fingers: {4 => finger}) }
        open = Hand::Shape.new(places: [[59, 4, 0]], cost: 0.0)
        expect(high.map { |shape| described_class.fingered?(low, shape) }).to(eq([false, true]))
        expect(described_class.fingered?(high.last, low)).to(be(true))
        expect(described_class.fingered?(low, open)).to(be(true))
      end

      it "gets fingers for them from the fingering of the whole piece" do
        fingered = Fingering.of(tab([[4, 1]], [[4, 3]], [[5, 0]], [[5, 1]], [[5, 3]], [[5, 1]]))
        slurs = fingered.slurs.map { |(tick, _), (start, _)|
          [start, tick].map { |at| fingered.shapes.fetch(at).fingers.values.first.to_i }
        }
        expect(slurs).not_to(be_empty)
        expect(slurs).to(all(satisfy { |from, to| from != to }))
        expect(Haste.of(fingered)).to(be_empty)
      end

      describe "in a finished tab" do
        let(:finished) { tab([[0, 0], [4, 1]], [[4, 3]], [[4, 1]], [[4, 0]]).slurred }

        it "spares the plucking hand, and nothing else" do
          letters = finished.steps.map { |step| finished.plucks[step.tick].finger(4) }
          expect(letters.map(&:empty?)).to(eq([false, true, false, true]))
          plain = Grading::Grade.for(finished.steps, clock: finished.clock)
          expect(finished.grade.strain).to(be < plain.strain)
          expect([finished.grade, plain].map(&:speed).uniq).to(be_one)
        end

        it "is written h and p in text, apart from the row of positions" do
          expect(finished.text).to(include("B |1h3-1p0-|", "p below the strings = hand position", "p = pull-off"))
          expect(tab([[4, 1]], [[5, 0]]).text).to(include("p = hand position.\n"))
        end

        it "is an arc with its technique in MusicXML, and comes back from there" do
          document = REXML::Document.new(finished.musicxml)
          types = -> (name) { document.get_elements("//notations//#{name}").map { |one| one.attributes["type"] } }
          expect(types.("slur")).to(eq(%w[start stop start stop]))
          expect(types.("hammer-on") + types.("pull-off")).to(eq(%w[start stop start stop]))
          expect(read_back(finished).notes.map(&:slurred)).to(eq([false, false, true, false, true]))
        end

        it "is in the data, and softer in MIDI" do
          notes = Tabs::Data.new(finished).to_h[:steps].map { |step| step[:notes].last }
          expect(notes.map { |note| note[:slur] }).to(eq([nil, "hammer-on", nil, "pull-off"]))
          expect(notes[1]).not_to(include(:pluck))
          sequence = MIDI::Sequence.new
          sequence.read(StringIO.new(finished.midi))
          loud = sequence.tracks.flat_map(&:events).grep(MIDI::NoteOn).map(&:velocity)
          # The second and the third are as far from the beat.
          expect(loud[-3].fdiv(loud[-2])).to(be_within(0.02).of(Math.sqrt(Tabs::Performance::SLURRED)))
        end
      end

      it "keeps those of a score for guitar" do
        written = tab([[0, 0], [4, 1]], [[4, 3]], [[5, 0]]).slurred
        in_folder do |folder|
          path = File.join(folder, "x.musicxml")
          File.write(path, written.musicxml)
          again = Mertz.tab(path)
          expect(again.markings.lead).to(be_empty)
          expect(again.markings.slurs).to(eq(written.markings.slurs))
          expect(Mertz.tab(path, transpose: 1).markings.slurs.map(&:last)).to(eq([63]))
        end
      end
    end
  end
end
