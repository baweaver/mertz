# typed: strict
# frozen_string_literal: true

require_relative "piano/spectrum"
require_relative "piano/intervals"

module Mertz
  module Listening
    # Writes down what somebody plays on a piano, with the model Transkun. It is a download of its own, under the
    # MIT license.
    #
    # Sources
    # - Y. Yan, F. Cwitkowitz and Z. Duan, "Skipping the Frame-Level: Event-Based Piano Transcription With
    #   Neural Semi-CRFs", 2021. https://proceedings.neurips.cc/paper/2021/hash/ac53fab47b547a0d47b77e424cf119ba-Abstract.html
    # - Y. Yan and Z. Duan, "Scoring Time Intervals Using Non-Hierarchical Transformer for Automatic Piano
    #   Transcription", 2024, for this version. https://arxiv.org/abs/2404.09466
    # - The model as it is used here: https://huggingface.co/TuesdayCrowd/transkun-onnx
    #
    # Method
    # The model hears sixteen seconds at a time, and says for every key how good a note from one moment to another
    # would be. Intervals finds the best notes of each key. A second, small model then says how loud each of them is
    # and where between two moments it starts and stops. The stretches overlap by half, and a note that goes on from
    # one into the next is one note.
    #
    # Why it was chosen
    # The recognizer that Mertz has for everything else knows no instrument well. This one knows only the piano.
    class Piano
      extend T::Sig

      FOLDER = T.let(File.join(Dir.home, ".cache", "mertz", "transkun"), String)

      # Samples a second, seconds that are heard at once, and seconds from one stretch to the next.
      RATE = 44_100
      STRETCH = 16
      STEP = 8

      # Pedals come before the keys, and the lowest key.
      PEDALS = 2
      LOWEST = 21
      KEYS = 90

      # Numbers that say what a moment is like for a key, and bytes in each.
      WIDTH = 256
      BYTES = 4

      # Degrees of loudness.
      LOUDEST = 127

      # The model's answer is a little wider than it should be, and is cut off here.
      WIDER = 0.99
      FARTHEST = 0.5

      # Near one half the formula for the middle of the answer divides nothing by nothing.
      NEAR_HALF = 1e-3

      # A note in seconds. begins and ends say if it does so inside the stretch that it was heard in.
      class Note < T::Struct
        const :pitch, Integer
        const :start, Float
        prop :stop, Float
        const :velocity, Integer
        const :begins, T::Boolean
        prop :ends, T::Boolean
      end

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def self.here? = File.file?(File.join(FOLDER, "transkun.onnx"))

      T::Sig::WithoutRuntime.sig { params(folder: String).void }
      def initialize(folder: FOLDER)
        require "onnxruntime"

        @spectrum = T.let(Spectrum.new(folder), Spectrum)
        @model = T.let(OnnxRuntime::InferenceSession.new(File.join(folder, "transkun.onnx")), T.untyped)
        @heads = T.let(OnnxRuntime::Model.new(File.join(folder, "transkun-heads.onnx")), T.untyped)
        @moment = T.let(@spectrum.hop.fdiv(RATE), Float)
        # A stretch starts on a whole moment.
        @step = T.let((STEP / @moment).ceil, Integer)
        @last = T.let((STRETCH / @moment).round, Integer)
        @heard = T.let(nil, T.nilable(Heard))
      end

      # The notes in order of time. samples are at RATE.
      T::Sig::WithoutRuntime.sig { params(samples: T::Array[Float]).returns(T::Array[Note]) }
      def call(samples)
        from = Array.new(KEYS, ((STRETCH - STEP) / @moment).floor)
        lines = Hash.new { |hash, pitch| hash[pitch] = [] }
        starts(samples).each do |first|
          hear(answer(samples, first), from:, first:).each { |note| join(lines[note.pitch], note) }
          # Only the next stretch has these.
          heard(samples).known.delete_if { |hop, _| hop < first }
        end

        @heard = nil
        lines.values.flat_map { |line| finished(line) }.sort_by { |note| [note.start, note.pitch] }
      end

      # When it starts to listen anew, in seconds. The first time is before the recording.
      T::Sig::WithoutRuntime.sig { params(samples: T::Array[Float]).returns(T::Array[Float]) }
      def times(samples) = starts(samples).map { |first| time_of(first) }

      # The notes of the stretch that starts at one of the times. call with the same samples doesn't hear that again.
      T::Sig::WithoutRuntime.sig { params(samples: T::Array[Float], time: Float).returns(T::Array[Note]) }
      def try(samples, time:)
        first = T.must(starts(samples).min_by { |one| (time_of(one) - time).abs })
        found = heard(samples).answers[first] = answer(samples, first)
        hear(found, from: Array.new(KEYS, 0), first:)
      end

      private

      # The best notes of a stretch, and what each key is like at each of its moments, as raw numbers.
      class Answer < T::Struct
        const :size, Integer
        const :ways, Intervals::Ways
        const :states, String
      end

      # What was worked out for a recording: the powers of its hops, and the model's answers for its stretches.
      class Heard < T::Struct
        const :samples, T::Array[Float]
        const :mean, Float
        const :known, Spectrum::Known, factory: -> { {} }
        const :answers, T::Hash[Integer, Answer], factory: -> { {} }
      end

      # Hops at which the stretches start, counted from the silence before the recording.
      T::Sig::WithoutRuntime.sig { params(samples: T::Array[Float]).returns(T::Array[Integer]) }
      def starts(samples)
        around = 2 * (STRETCH - STEP) * RATE
        (0...(samples.size + around).fdiv(@spectrum.hop).ceil).step(@step).to_a
      end

      T::Sig::WithoutRuntime.sig { params(first: Integer).returns(Float) }
      def time_of(first) = (first * @spectrum.hop).fdiv(RATE) - (STRETCH - STEP)

      T::Sig::WithoutRuntime.sig { params(samples: T::Array[Float]).returns(Heard) }
      def heard(samples)
        last = @heard
        return last if last && last.samples.equal?(samples)

        @heard = Heard.new(samples:, mean: samples.sum(0.0) / [samples.size, 1].max)
      end

      # From before, if the stretch was tried.
      T::Sig::WithoutRuntime.sig { params(samples: T::Array[Float], first: Integer).returns(Answer) }
      def answer(samples, first)
        heard = heard(samples)
        kept = heard.answers[first]
        return kept if kept

        sound = stretch(samples, from: first * @spectrum.hop - (STRETCH - STEP) * RATE)
        rows = @spectrum.call(sound, at: first, known: heard.known, mean: heard.mean)
        points, states = @model.run(%w[S ctx], {"featuresBatch" => [rows]}, output_type: :ort_value)
        size = rows.size
        ways = Intervals.ways(raw(points, size * size * KEYS), size:, keys: KEYS)
        Answer.new(size:, ways:, states: raw(states, KEYS * size * WIDTH))
      end

      # With silence where there is no recording.
      T::Sig::WithoutRuntime.sig { params(samples: T::Array[Float], from: Integer).returns(T::Array[Float]) }
      def stretch(samples, from:)
        before = [-from, 0].max
        inside = samples[[from, 0].max, STRETCH * RATE - before] || []
        Array.new(before, 0.0) + inside + Array.new(STRETCH * RATE - before - inside.size, 0.0)
      end

      # The notes of one stretch. from says where each key goes on, and is set for the next one.
      T::Sig::WithoutRuntime.sig {
        params(answer: Answer, from: T::Array[Integer], first: Integer).returns(T::Array[Note])
      }
      def hear(answer, from:, first:)
        intervals = answer.ways.follow(from:)
        found = intervals.each_with_index.flat_map { |list, key| list.map { |start, last| [key, start, last] } }
        told = attributes(answer.states, found, size: answer.size)
        found.zip(told).group_by { |(key, _, _), _| key }.each { |key, list| from[key] = goes_on(list) }
        (0...KEYS).each { |key| from[key] = 0 if intervals.fetch(key).empty? }
        notes_of(found.zip(told), at: time_of(first))
      end

      # The numbers of an answer as they are, since a Ruby array of forty million would take long.
      T::Sig::WithoutRuntime.sig { params(value: T.untyped, count: Integer).returns(String) }
      def raw(value, count) = value.data_ptr.read_bytes(count * BYTES)

      # Where the last note that ended lies in the next stretch.
      T::Sig::WithoutRuntime.sig { params(list: T.untyped).returns(Integer) }
      def goes_on(list)
        ended = list.select { |(_, _, last), told| last < @last || told.fetch(:ends) }.map { |(_, _, last), _| last }
        [(ended.last || 0) - @step, 0].max
      end

      # How loud each note is, how far it is from its moments, and whether it begins and ends there.
      T::Sig::WithoutRuntime.sig { params(states: String, found: T.untyped, size: Integer).returns(T.untyped) }
      def attributes(states, found, size:)
        return [] if found.empty?

        rows = found.map { |key, first, last|
          one, other = [first, last].map { |moment| state(states, key * size + moment) }
          [*one, *other, *T.must(one).zip(T.must(other)).map { |a, b| a * b.to_f }]
        }
        loud, times = @heads.predict({"attr" => rows}).values_at("velLogits", "ofRaw")
        loud.zip(times).map { |levels, answers| attribute(levels, answers) }
      end

      # What a key is like at a moment.
      T::Sig::WithoutRuntime.sig { params(states: String, place: Integer).returns(T::Array[Float]) }
      def state(states, place)
        T.cast(T.unsafe(states).unpack("e#{WIDTH}", offset: place * WIDTH * BYTES), T::Array[Float])
      end

      T::Sig::WithoutRuntime.sig { params(levels: T.untyped, answers: T.untyped).returns(T::Hash[Symbol, T.untyped]) }
      def attribute(levels, answers)
        early, late, begins, ends = answers
        {
          velocity: levels.index(levels.max).clamp(1, LOUDEST),
          start: middle(early),
          stop: middle(late),
          begins: begins.positive?,
          ends: ends.positive?
        }
      end

      # The mean of a continuous Bernoulli distribution, as a part of a moment to either side.
      # https://en.wikipedia.org/wiki/Continuous_Bernoulli_distribution
      T::Sig::WithoutRuntime.sig { params(answer: Float).returns(Float) }
      def middle(answer)
        share = 1 / (1 + Math.exp(-answer))
        away = share - FARTHEST
        mean = away.abs > NEAR_HALF ? share / (2 * away) + 1 / (Math.log(1 - share) - Math.log(share)) : FARTHEST +
          away /
          3
        ((mean - FARTHEST) / WIDER).clamp(-FARTHEST, FARTHEST)
      end

      T::Sig::WithoutRuntime.sig { params(told: T.untyped, at: Float).returns(T::Array[Note]) }
      def notes_of(told, at:)
        stops = Hash.new(0.0)
        notes = told.map do |place, one|
          key, first, last = place
          start = [(first + one[:start]) * @moment, stops[key]].max
          stops[key] = [(last + one[:stop]) * @moment, start].max
          note(place, one, start: [start + at, 0.0].max, stop: stops[key] + at)
        end

        notes.reject { |note| note.pitch < LOWEST }.sort_by { |note| [note.start, note.stop] }
      end

      T::Sig::WithoutRuntime.sig { params(place: T.untyped, one: T.untyped, start: Float, stop: Float).returns(Note) }
      def note(place, one, start:, stop:)
        key, first, last = place
        Note.new(
          pitch: key - PEDALS + LOWEST,
          start:,
          stop: [stop, start].max,
          velocity: one[:velocity],
          begins: first.positive? || one[:begins],
          ends: last < @last || one[:ends]
        )
      end

      # What overlaps with the note before is the same one, heard better if its beginning is there too.
      T::Sig::WithoutRuntime.sig { params(line: T::Array[Note], note: Note).void }
      def join(line, note)
        before = line.last
        if before.nil? || note.start >= before.stop
          line << note if note.begins
        elsif note.begins
          line[-1] = note
        else
          before.stop = [note.stop, before.stop].max
          before.ends = note.ends
        end
      end

      # A note ends where the next one of its key starts, and the last one with the recording.
      T::Sig::WithoutRuntime.sig { params(line: T::Array[Note]).returns(T::Array[Note]) }
      def finished(line)
        line.last&.ends = true
        whole = line.select(&:ends)
        whole.zip(whole.drop(1)) { |one, other| one.stop = [one.stop, other.start].min if other }
        whole.select { |note| note.start < note.stop }
      end
    end
  end
end

require_relative "piano/files"
require_relative "piano/missed"
