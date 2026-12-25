# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    # Frames as the recognizer would hear these notes. Each is [pitch, start, stop] in
    # seconds, with the strength of its attack and its loudness.
    def self.frames_of(notes, length: 4.0)
      step = BeatFinder::STEP
      (0..(length / step).floor).map do |index|
        time = index * step
        onsets = Array.new(88, 0.0)
        sounding = Array.new(88, 0.0)
        notes.each do |pitch, start, stop, attack = 0.9, loudness = 0.8|
          key = pitch - Recognizer::LOWEST_PITCH
          onsets[key] = [onsets[key], attack].max if (time - start).abs <= step / 2
          sounding[key] = [sounding[key], loudness].max if time.between?(start, stop)
        end

        Frame.new(time:, onsets:, sounding:)
      end
    end
  end
end
