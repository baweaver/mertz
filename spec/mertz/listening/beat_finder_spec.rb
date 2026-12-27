# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    RSpec.describe BeatFinder do
      def pulse(bpm, count: 32)
        Array.new(count) do |index|
          start = 0.5 + index * 60.0 / bpm
          HeardNote.new(pitch: 60, start:, stop: start + 0.3, attack: 0.9, loudness: 0.8)
        end
      end

      [72, 96, 132].each do |bpm|
        it "finds #{bpm} beats a minute" do
          expect(BeatFinder.new(pulse(bpm)).bpm).to be_within(2).of(bpm)
        end
      end

      it "puts the beats on the notes" do
        notes = pulse(90)
        beats = BeatFinder.new(notes).beats
        far = notes.map { |note| beats.map { |beat| (beat - note.start).abs }.min }
        expect(far.max).to be < 0.05
      end

      it "takes a tempo it is given" do
        expect(
          BeatFinder
            .new(pulse(120), bpm: 60.0)
            .beats
            .each_cons(2)
            .map { |one, other| other - one }
        )
          .to all(be_within(0.1).of(1.0))
      end
    end
  end
end
