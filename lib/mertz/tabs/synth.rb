# typed: strict
# frozen_string_literal: true

require "stringio"
require "wavefile"

module Mertz
  module Tabs
    # Plays a finished tab on a plucked string made from arithmetic (Karplus and
    # Strong's method), so no recorded samples or sound fonts are involved. It
    # has the notes of the tab, as loud as in a Performance and at its Pace.
    # https://doi.org/10.2307/3680062
    class Synth
      extend T::Sig

      # Samples a second.
      RATE = 44_100

      # Seconds after the last note ends.
      TAIL = 1.5

      # Seconds for a stopped string to die away.
      RELEASE = 0.08

      # Seconds that any note sounds.
      LONGEST = 7.0

      # Seconds from one string to the next where the thumb brushes over several. The last one is on the beat, with the
      # fingers. How fast is a matter of taste.
      BRUSH = 0.012

      # The string.

      # Hertz.
      CONCERT_A = 440.0
      CONCERT_A_PITCH = 69
      LOW_E_PITCH = 40

      # Seconds until the lowest string is silent.
      LOW_E_DECAY = 6.5

      # Higher notes die sooner.
      DECAY_PER_SEMITONE = 0.055

      # As a share of the first loudness.
      SILENCE = 0.001

      # Samples that softening adds to each trip.
      AVERAGING_DELAY = 0.5

      # Samples left for fine tuning.
      SHORTEST_TUNING_DELAY = 0.3

      # The fingertip.

      # Times the first noise is smoothed.
      SOFTNESS = 3

      # A fifth of the way along the string.
      PLUCKING_POINT = 5

      # How much of the noise of a fingertip there is, next to the string that it pulls.
      TOUCH = 0.35

      # How loud the loudest moment gets, as a share of what the file can hold.
      HEADROOM = 0.89

      class SoundingNote < T::Struct
        # In seconds.
        const :start, Float
        const :length, Float
        const :pitch, Integer
        const :loudness, Float
      end

      # others play along.
      T::Sig::WithoutRuntime.sig { params(tab: Tab, others: T::Array[Tab]).void }
      def initialize(tab, others: [])
        @pace = T.let(Pace.new([tab, *others]), Pace)
        @notes = T.let(
          [tab, *others].flat_map { |part|
            # Whoever plays along with a tune has none.
            tune = part.equal?(tab) || tab.markings.lead.empty?
            performance = Performance.new(part, tune:)
            part.steps.flat_map { |step| sounding(step, tab: part, performance:) }
          },
          T::Array[SoundingNote]
        )
      end

      # A mono 16-bit WAV file.
      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_wav
        samples = mix
        peak = T.must(samples.map(&:abs).max)
        scale = peak.zero? ? 0 : HEADROOM / peak
        sound = WaveFile::Buffer.new(
          samples.map { |sample| sample * scale },
          WaveFile::Format.new(:mono, :float, RATE)
        )
        file = StringIO.new("".b)
        WaveFile::Writer.new(file, WaveFile::Format.new(:mono, :pcm_16, RATE)) do |writer|
          writer.write(sound)
        end

        file.string
      end

      private

      T::Sig::WithoutRuntime.sig {
        params(step: Guitar::Step, tab: Tab, performance: Performance).returns(T::Array[SoundingNote])
      }
      def sounding(step, tab:, performance:)
        beat = @pace.seconds_at(step.tick)
        early = brushed(step, tab:)
        step.shape.places.map do |pitch, string, _|
          start = [beat - early.fetch(string, 0.0), 0.0].max
          SoundingNote.new(
            start:,
            length: @pace.seconds_at(step.ends.fetch(pitch)) - start,
            pitch:,
            loudness: performance.loudness(step.tick, pitch:)
          )
        end
      end

      # String => how many seconds before the beat it sounds, for those that the thumb brushes over. One finger can't
      # pluck two strings at once.
      T::Sig::WithoutRuntime.sig { params(step: Guitar::Step, tab: Tab).returns(T::Hash[Integer, Float]) }
      def brushed(step, tab:)
        grasp = tab.plucks[step.tick]&.grasp || {}
        strings = grasp.select { |_, finger| finger == Guitar::Plucking::THUMB }.keys.sort
        strings.each_with_index.to_h { |string, index| [string, (strings.size - 1 - index) * BRUSH] }
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
      def mix
        finish = T.must(@notes.map { |note| note.start + note.length }.max)
        mixed = Array.new(((finish + TAIL) * RATE).ceil, 0.0)
        @notes.group_by(&:pitch).each do |pitch, notes|
          longest = T.must(notes.map(&:length).max)
          string = pluck(pitch, seconds: [longest, LONGEST].min + RELEASE)
          notes.each { |note| add(note, string:, mixed:) }
        end

        mixed
      end

      # Adds one note to the mix, fading once the finger leaves the string.
      T::Sig::WithoutRuntime.sig { params(note: SoundingNote, string: T::Array[Float], mixed: T::Array[Float]).void }
      def add(note, string:, mixed:)
        first = samples_in(note.start)
        held = samples_in(note.length)
        fade = samples_in(RELEASE)
        count = [held + fade, string.size, mixed.size - first].min
        index = 0
        # The busiest loop here, so no blocks.
        while index < count
          level = index < held ? note.loudness : note.loudness * (1 - (index - held).fdiv(fade))
          mixed[first + index] = T.unsafe(mixed)[first + index] + T.unsafe(string)[index] * level
          index += 1
        end
      end

      T::Sig::WithoutRuntime.sig { params(seconds: Float).returns(Integer) }
      def samples_in(seconds) = (seconds * RATE).round

      # A burst of noise goes round a delay line one period long, losing a little of
      # its brightness and strength each time. An all-pass filter adds the fraction
      # of a sample that puts it in tune.
      T::Sig::WithoutRuntime.sig { params(pitch: Integer, seconds: Float).returns(T::Array[Float]) }
      def pluck(pitch, seconds:)
        frequency = CONCERT_A * 2.0 ** (pitch - CONCERT_A_PITCH).fdiv(OCTAVE)
        period = RATE / frequency
        size = (period - AVERAGING_DELAY - SHORTEST_TUNING_DELAY).floor
        fraction = period - AVERAGING_DELAY - size
        decay = LOW_E_DECAY - DECAY_PER_SEMITONE * (pitch - LOW_E_PITCH)
        ring(
          burst(size, seed: pitch),
          samples: (seconds * RATE).ceil,
          tuning: (1 - fraction) / (1 + fraction),
          # How much is left after each trip.
          kept: SILENCE ** (1 / (frequency * decay))
        )
      end

      T::Sig::WithoutRuntime.sig do
        params(line: T::Array[Float], samples: Integer, tuning: Float, kept: Float)
          .returns(T::Array[Float])
      end
      def ring(line, samples:, tuning:, kept:)
        last = T.let(0.0, Float)
        before = T.let(0.0, Float)
        tuned = T.let(0.0, Float)
        place = 0
        Array.new(samples) do
          now = T.unsafe(line)[place]
          softened = kept * (now + last) / 2
          last = now
          tuned = tuning * (softened - tuned) + before
          before = softened
          line[place] = tuned
          place = place + 1 == line.size ? 0 : place + 1
          now
        end
      end

      # Nylon under a fingertip: soft noise, without the overtones that have a still
      # point where the string is plucked. A seed keeps each note the same every time.
      T::Sig::WithoutRuntime.sig { params(size: Integer, seed: Integer).returns(T::Array[Float]) }
      def burst(size, seed:)
        random = Random.new(seed)
        noise = Array.new(size) { random.rand(-1.0..1.0) }
        SOFTNESS.times {
          noise = noise.zip(noise.rotate(-1)).map { |sample, before| (sample + before) / 2 }
        }
        noise = noise.zip(noise.rotate(-size / PLUCKING_POINT)).map { |sample, reflected|
          sample - reflected
        }
        shape = evened(pulled(size))
        evened(evened(noise).zip(shape).map { |sample, pull| TOUCH * sample + T.must(pull) })
      end

      # The string as it is pulled to the side, a corner where the finger is. It has more of its own note than of any
      # overtone. Noise alone has them by chance, and then a note can sound an octave too high.
      T::Sig::WithoutRuntime.sig { params(size: Integer).returns(T::Array[Float]) }
      def pulled(size)
        corner = size.fdiv(PLUCKING_POINT)
        Array.new(size) { |at| at < corner ? at / corner : (size - at) / (size - corner) }
      end

      # Around zero, and as strong as any other.
      T::Sig::WithoutRuntime.sig { params(samples: T::Array[Float]).returns(T::Array[Float]) }
      def evened(samples)
        middle = samples.sum / samples.size
        power = Math.sqrt(samples.sum { |sample| (sample - middle) ** 2 } / samples.size)
        samples.map { |sample| (sample - middle) / power }
      end
    end
  end
end
