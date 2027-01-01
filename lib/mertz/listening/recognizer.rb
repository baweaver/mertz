# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # What the model hears at one moment, with a number from 0 to 1 for each piano
    # key: how strongly it is being struck, and how strongly it is sounding.
    class Frame < T::Struct
      const :time, Float
      const :onsets, T::Array[Float]
      const :sounding, T::Array[Float]
    end

    # Runs basic-pitch, a small neural network from Spotify that hears notes in
    # recordings of any instrument. The model is a separate download with a license of
    # its own, so it isn't part of Mertz.
    # https://github.com/spotify/basic-pitch
    class Recognizer
      extend T::Sig

      MODEL = T.let(File.join(Dir.home, ".cache", "mertz", "basic-pitch.onnx"), String)
      HINT = "To get it: mertz setup"

      # The names that the model gives to what goes in and comes out.
      INPUT = "serving_default_input_2:0"
      SOUNDING = "StatefulPartitionedCall:1"
      ONSETS = "StatefulPartitionedCall:2"

      # The MIDI number of the model's first key, the lowest A on a piano.
      LOWEST_PITCH = 21

      # Samples from one frame to the next.
      HOP = 256

      # The model hears two seconds at a time. It is least sure at the edges, so the
      # stretches overlap and the first and last frames of each are thrown away.
      STRETCH = T.let(2 * Recording::RATE - HOP, Integer)
      EDGE_FRAMES = 15
      EDGE = T.let(EDGE_FRAMES * HOP, Integer)
      STEP = T.let(STRETCH - 2 * EDGE, Integer)

      T::Sig::WithoutRuntime.sig { params(model: String).void }
      def initialize(model: MODEL)
        require "onnxruntime"

        raise Error, "Listening needs the basic-pitch model. #{HINT}" unless File.file?(model)

        @model = T.let(OnnxRuntime::Model.new(model), T.untyped)
      rescue LoadError
        raise Error, Setup::ADD_GEM
      end

      T::Sig::WithoutRuntime.sig { params(recording: Recording).returns(T::Array[Frame]) }
      def frames(recording)
        samples = Array.new(EDGE, 0.0) + recording.samples
        length = recording.samples.size.fdiv(Recording::RATE)
        starts = (0...samples.size).step(STEP)
        starts
          .flat_map { |start| hear(T.must(samples[start, STRETCH]), from: start) }
          .select { |frame| frame.time < length }
      end

      private

      # The frames in the middle of one stretch.
      T::Sig::WithoutRuntime.sig { params(samples: T::Array[Float], from: Integer).returns(T::Array[Frame]) }
      def hear(samples, from:)
        padded = samples + Array.new(STRETCH - samples.size, 0.0)
        heard = @model.predict({INPUT => [padded.map { |sample| [sample] }]})
        onsets, sounding = heard.fetch(ONSETS).first, heard.fetch(SOUNDING).first
        (EDGE_FRAMES...onsets.size - EDGE_FRAMES).map do |index|
          time = (from - EDGE + index * HOP).fdiv(Recording::RATE)
          Frame.new(time:, onsets: onsets[index], sounding: sounding[index])
        end
      end
    end
  end
end
