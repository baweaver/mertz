# typed: strict
# frozen_string_literal: true

require "json"

module Mertz
  module Listening
    class Piano
      # What the model reads: for every hop of the sound how loud each of 229 bands is, through six windows of
      # different widths. A wide window tells pitches apart, and a narrow one tells when they start.
      class Spectrum
        extend T::Sig

        Row = T.type_alias { T::Array[Float] }

        # So that silence isn't divided by nothing.
        TINY = 1e-8

        # Each does a part of the moments, since this takes longer than the model does.
        WORKERS = 4

        # folder has the files that come with the model.
        sig { params(folder: String).void }
        def initialize(folder)
          setup = JSON.parse(File.read(File.join(folder, "params.json")))
          @size = T.let(setup.fetch("windowSize"), Integer)
          @hop = T.let(setup.fetch("hopSize"), Integer)
          @least = T.let(setup.fetch("eps"), Float)
          @windows = T.let(read(folder, "windows.f32").each_slice(@size).to_a, T::Array[Row])
          @bands = T.let(bands_in(read(folder, "freq2mels.f32"), setup.fetch("nMels")), T::Array[[Integer, Row]])
          @fourier = T.let(Fourier.new(@size), Fourier)
        end

        sig { returns(Integer) }
        attr_reader :hop

        # The numbers of all bands and windows, one hop after another.
        sig { params(samples: Row).returns(T::Array[T::Array[Row]]) }
        def call(samples)
          count = samples.size.fdiv(@hop).ceil + 1
          sound = Array.new(@size / 2, 0.0) + samples
          sound.concat(Array.new((count - 1) * @hop + @size - sound.size, 0.0))
          mean, spread = measured(sound, count:)
          rows = (0...count).to_a
          side_by_side(rows.each_slice((count.to_f / WORKERS).ceil).to_a) do |some|
            some.map { |row| banded((sound[row * @hop, @size] || []).map { |sample| (sample - mean) / spread }) }
          end
        end

        private

        # What the block makes of each part, put together. Windows has no fork, and goes one after another.
        sig {
          params(parts: T::Array[T.untyped], work: T.proc.params(part: T.untyped).returns(T.untyped))
            .returns(T.untyped)
        }
        def side_by_side(parts, &work)
          return parts.flat_map(&work) unless Process.respond_to?(:fork)

          parts.map { |part| started(part, work) }.flat_map { |worker, read|
            Marshal.load(read.read).tap { Process.wait(worker) }
          }
        end

        # Another process, and where to read what it makes.
        sig { params(part: T.untyped, work: T.untyped).returns([Integer, IO]) }
        def started(part, work)
          read, write = IO.pipe
          [read, write].each(&:binmode)
          worker = fork do
            write.write(Marshal.dump(work.call(part)))
            write.close
            exit!(true)
          end

          write.close
          [worker, read]
        end

        sig { params(folder: String, name: String).returns(Row) }
        def read(folder, name) = T.cast(File.binread(File.join(folder, name)).unpack("e*"), Row)

        # Each filter from its first frequency, since most of it is nothing.
        sig { params(filters: Row, count: Integer).returns(T::Array[[Integer, Row]]) }
        def bands_in(filters, count)
          filters.each_slice(count).to_a.transpose.map do |filter|
            first = filter.index { |share| share != 0 } || 0
            last = filter.rindex { |share| share != 0 } || 0
            [first, filter[first..last] || []]
          end
        end

        # The average and the spread of all the stretches, where a sample counts as often as it is in one.
        sig { params(sound: Row, count: Integer).returns([Float, Float]) }
        def measured(sound, count:)
          total = squares = 0.0
          count.times do |row|
            (sound[row * @hop, @size] || []).each do |sample|
              total += sample
              squares += sample * sample
            end
          end

          all = count * @size
          mean = total / all
          [mean, Math.sqrt([(squares - all * mean * mean) / (all - 1), 0.0].max) + TINY]
        end

        # By band, and then by window.
        sig { params(stretch: Row).returns(T::Array[Row]) }
        def banded(stretch)
          seen = @windows.map { |window| stretch.zip(window).map { |sample, share| sample * share.to_f } }
          powers = seen.each_slice(2).flat_map { |one, other| @fourier.powers(T.must(one), T.must(other)) }
          quiet = Math.log(@least)
          powers.map { |power| @bands.map { |band| level(power, band, quiet:) } }.transpose
        end

        # From 0 for silence.
        sig { params(power: T.untyped, band: [Integer, Row], quiet: Float).returns(Float) }
        def level(power, band, quiet:)
          first, filter = band
          sum = 0.0
          filter.each_with_index { |share, index| sum += share * power[first + index] }
          (Math.log(sum / @size + @least) - quiet) / -quiet
        end
      end
    end
  end
end
