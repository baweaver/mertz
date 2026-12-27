# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      RSpec.describe Sections::Ear do
        # Frames as the recognizer gives them: a stretch of 142, and the next one starts after 141.27 of them.
        def frames(seconds:)
          step = described_class::STEP
          (0..seconds)
            .flat_map { |stretch|
              Array.new(142) { |index| (stretch * 141.27 + index) * step }
            }
            .map { |time|
              onsets = Array.new(88, 0.0)
              onsets[40] = 0.9 if (time - 60.0).abs < step / 2
              Frame.new(time:, onsets:, sounding: Array.new(88, 0.0))
            }
        end

        it "is still on time after a minute" do
          ear = described_class.new(frames(seconds: 45))
          row = (0...ear.size).max_by { |at| ear.onset(61, row: at) }
          expect(row * described_class::STEP).to(be_within(0.02).of(60.0))
        end

        it "hears a note that the recording starts with" do
          ear = described_class.new(Listening.frames_of([[60, 0.0, 4.0, 0.5, 0.8]]))
          expect(ear.starts(60)).to(eq([0]))
        end

        it "hears nothing after the end" do
          ear = described_class.new(Listening.frames_of([[60, 0.0, 4.0]]))
          expect(ear.names(ear.size + 2...ear.size + 5)).to(all(eq(0.0)))
          expect(ear.struck(60, row: ear.size + 20)).to(eq(0.0))
        end
      end
    end
  end
end
