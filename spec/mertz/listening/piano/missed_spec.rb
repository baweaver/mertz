# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    class Piano
      RSpec.describe Missed do
        let(:rate) { 8_000 }
        let(:random) { Random.new(3) }

        # A tune, and a bass under it that the model for pianos didn't hear.
        let(:tune) { Array.new(40) { |at| [66 + random.rand(12), at * 0.5, at * 0.5 + 0.4] } }
        let(:bass) { [41, 10.0, 12.0] }

        let(:notes) do
          tune.map { |pitch, start, stop|
            Note.new(pitch:, start:, stop:, velocity: 60, begins: true, ends: true)
          }
        end

        def ear(*played)
          Sections::Ear.new(Listening.frames_of(played.map { |one| [*one, 0.8, 0.8] }, length: 22.0))
        end

        # A tone that starts with the bass, or nothing.
        def recording(tone:)
          turn = 2 * Math::PI * 440 * 2.0 ** ((41 - 69) / 12.0) / rate
          samples = Array.new(20 * rate) { |at| tone && at > 10 * rate ? 0.2 * Math.sin(turn * at) : 0.0 }
          Recording.new(title: "a", samples:, rate:)
        end

        def missed(tone: true, beside: ear(*tune, bass))
          described_class.new(ear(*tune, bass), recording: recording(tone:), beside:).among(notes)
        end

        it "finds a note that the sound and another recording have" do
          found = missed
          expect(found.map(&:pitch)).to(eq([41]))
          expect(found.first.start).to(be_within(0.02).of(10.0))
          expect(found.first.stop).to(be_within(0.1).of(12.0))
        end

        it "doesn't believe what the sound hasn't" do
          expect(missed(tone: false)).to(be_empty)
        end

        it "doesn't believe what the other recording hasn't" do
          expect(missed(beside: ear(*tune))).to(be_empty)
        end
      end
    end
  end
end
