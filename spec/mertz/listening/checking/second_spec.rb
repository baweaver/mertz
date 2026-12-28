# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    module Checking
      RSpec.describe Second do
        let(:random) { Random.new(3) }

        # A tune that never comes back, two notes a second, as pitch, start and stop.
        let(:song) { Array.new(100) { |at| [60 + random.rand(24), at * 0.5, at * 0.5 + 0.4] } }

        # The same later, slower, higher and an octave down, with half a minute of something else in the middle.
        let(:other) do
          song.map do |pitch, start, stop|
            later = start > 25 ? 12.0 : 2.0
            [pitch + 3 - 12, start * 1.05 + later, stop * 1.05 + later, 0.8, 0.8]
          end
        end

        def ear(notes, length: 75.0) = Sections::Ear.new(Listening.frames_of(notes, length:))

        def second(notes) = described_class.new(ear(notes), starts: song.map { |pitch, start, _| [start, pitch] })

        it "finds the same place in another key, at another speed and after a passage that is only in one" do
          path = Alignment.new(song.map { |pitch, start, _| [start, pitch] }, ear: ear(other))
          expect(path.up).to(eq(3))
          expect(path.time_of(10.0)).to(be_within(0.15).of(12.5))
          expect(path.time_of(40.0)).to(be_within(0.15).of(54.0))
        end

        it "is sure of the same music, and not of another" do
          expect(second(other)).to(be_sure)
          strange = Array.new(100) { |at| [60 + random.rand(24), at * 0.61, at * 0.61 + 0.4, 0.8, 0.8] }
          expect(second(strange)).not_to(be_sure)
        end

        it "says what is held there, an octave lower too" do
          pitch, start, = song.fetch(20)
          expect(second(other).held(pitch, from: start)).to(be > 0.4)
          expect(second(other).held(pitch + 1, from: start)).to(be < 0.1)
        end

        it "says whether a note starts there" do
          pitch, start, = song.fetch(70)
          expect(second(other).starts?(pitch, at: start)).to(be(true))
          expect(second(other).starts?(pitch + 1, at: start)).to(be(false))
        end
      end
    end
  end
end
