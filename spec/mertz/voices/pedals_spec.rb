# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe Pedals do
      # A tune in eighths, and the B above it on the sixteenths between, as in Asturias.
      let(:tune) { [52, 59, 60, 57, 59, 55] * 4 }
      let(:notes) {
        tune.each_with_index.flat_map { |pitch, at|
          [[at * 24, at * 24 + 12, pitch], [at * 24 + 12, at * 24 + 24, 59]]
        }
      }

      def song(notes)
        Songs::Midi::Song.new(tracks: [notes], tempos: [[0.0, 80.0]], meters: [[0, 3, 4]], keys: [[0.0, 1]])
      end

      it "finds the note that comes between all the others" do
        expect(described_class.in(notes)).to(eq(tune.each_index.map { |at| [at * 24 + 12, 59] }.to_set))
      end

      it "leaves a trill and slow repeats alone" do
        trill = Array.new(24) { |at| [at * 12, at * 12 + 12, 59 + at % 2] }
        slow = notes.map { |start, stop, pitch| [start * 8, stop * 8, pitch] }
        expect(described_class.in(trill)).to(be_empty)
        expect(described_class.in(slow)).to(be_empty)
      end

      it "isn't the tune, though the tune may have the same note" do
        found = FoundTune.split(song(notes)).tracks.first
        expect(found.map(&:first)).to(all(satisfy { |tick| (tick % 24).zero? }))
        expect(found.map(&:last).uniq).to(include(52, 60, 57, 55))
      end

      describe "on a guitar" do
        let(:tab) {
          source = Source.new(title: "Pedal", song: song(notes))
          Maker.new(source, tuning: "standard", transpose: 0, tune: :found).levels.fetch(:main)
        }

        it "stays where it was written, on the open string" do
          between = tab.steps.reject { |step| (step.tick % 24).zero? }
          expect(between.flat_map { |step| step.shape.pitches }.uniq).to(eq([59]))
          expect(between.flat_map { |step| step.shape.frets }).to(be_empty)
        end

        it "leaves the thumb the tune, and the fingers the repeats" do
          plucks = Guitar::Plucking.new.call(tab.steps, clock: tab.clock)
          thumbs = tab.steps.zip(plucks).select { |_, pluck| pluck.grasp.value?(Guitar::Plucking::THUMB) }.map(&:first)
          expect(thumbs).not_to(be_empty)
          expect(thumbs.map { |step| step.tick % 24 }.uniq).to(eq([0]))
        end
      end
    end
  end
end
