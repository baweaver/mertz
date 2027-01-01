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

        # Hop => the power of every window and band there.
        Known = T.type_alias { T::Hash[Integer, T::Array[Row]] }

        # So that silence isn't divided by nothing.
        TINY = 1e-8

        # Each does a part of the moments, since this takes longer than the model does.
        WORKERS = 4

        # folder has the files that come with the model.
        T::Sig::WithoutRuntime.sig { params(folder: String).void }
        def initialize(folder)
          setup = JSON.parse(File.read(File.join(folder, "params.json")))
          @size = T.let(setup.fetch("windowSize"), Integer)
          @hop = T.let(setup.fetch("hopSize"), Integer)
          @least = T.let(setup.fetch("eps"), Float)
          @windows = T.let(read(folder, "windows.f32").each_slice(@size).to_a, T::Array[Row])
          @bands = T.let(bands_in(read(folder, "freq2mels.f32"), setup.fetch("nMels")), T::Array[[Integer, Row]])
          @fourier = T.let(Fourier.new(@size), Fourier)
        end

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :hop

        # The numbers of all bands and windows, one hop after another. at is the hop that the samples start at in the
        # recording. Stretches overlap, so what was worked out for one is in known for the next, by hop. For that, all of
        # them need the same mean, which is the average sample.
        T::Sig::WithoutRuntime.sig {
          params(samples: Row, at: Integer, known: Known, mean: T.nilable(Float)).returns(T::Array[T::Array[Row]])
        }
        def call(samples, at: 0, known: {}, mean: nil)
          count = samples.size.fdiv(@hop).ceil + 1
          sound = Array.new(@size / 2, 0.0) + samples
          sound.concat(Array.new((count - 1) * @hop + @size - sound.size, 0.0))
          average, spread = measured(sound, count:)
          whole = whole_rows(samples)
          rows = (0...count).to_a
          fresh = rows.reject { |row| whole.cover?(row) && known.key?(at + row) }
          found = fresh.zip(summed(fresh, sound, mean: mean || average)).to_h
          # Around the edges there is silence that the recording doesn't have.
          found.each { |row, powers| known[at + row] = T.must(powers) if whole.cover?(row) }
          levels(rows.map { |row| found[row] || known.fetch(at + row) }, spread:)
        end

        private

        # Those whose windows lie inside of the samples.
        T::Sig::WithoutRuntime.sig { params(samples: Row).returns(T::Range[Integer]) }
        def whole_rows(samples)
          reach = (@size / 2).fdiv(@hop).ceil
          (reach..samples.size / @hop - reach)
        end

        # The powers of some rows, by window and band.
        T::Sig::WithoutRuntime.sig {
          params(rows: T::Array[Integer], sound: Row, mean: Float).returns(T::Array[T::Array[Row]])
        }
        def summed(rows, sound, mean:)
          return [] if rows.empty?

          side_by_side(rows.each_slice((rows.size.to_f / WORKERS).ceil).to_a) do |some|
            some.map { |row| banded((sound[row * @hop, @size] || []).map { |sample| sample - mean }) }
          end
        end

        # What the block makes of each part, put together. Windows has no fork, and goes one after another.
        T::Sig::WithoutRuntime.sig {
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
        T::Sig::WithoutRuntime.sig { params(part: T.untyped, work: T.untyped).returns([Integer, IO]) }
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

        T::Sig::WithoutRuntime.sig { params(folder: String, name: String).returns(Row) }
        def read(folder, name) = T.cast(File.binread(File.join(folder, name)).unpack("e*"), Row)

        # Each filter from its first frequency, since most of it is nothing.
        T::Sig::WithoutRuntime.sig { params(filters: Row, count: Integer).returns(T::Array[[Integer, Row]]) }
        def bands_in(filters, count)
          filters.each_slice(count).to_a.transpose.map do |filter|
            first = filter.index { |share| share != 0 } || 0
            last = filter.rindex { |share| share != 0 } || 0
            [first, filter[first..last] || []]
          end
        end

        # The average and the spread of all the stretches, where a sample counts as often as it is in one.
        T::Sig::WithoutRuntime.sig { params(sound: Row, count: Integer).returns([Float, Float]) }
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

        # By window, and then by band.
        T::Sig::WithoutRuntime.sig { params(stretch: Row).returns(T::Array[Row]) }
        def banded(stretch)
          seen = @windows.map { |window| stretch.zip(window).map { |sample, share| sample * share.to_f } }
          powers = seen.each_slice(2).flat_map { |one, other| @fourier.powers(T.must(one), T.must(other)) }
          powers.map { |power| @bands.map { |band| power_in(power, band) } }
        end

        T::Sig::WithoutRuntime.sig { params(power: T.untyped, band: [Integer, Row]).returns(Float) }
        def power_in(power, band)
          first, filter = band
          sum = 0.0
          filter.each_with_index { |share, index| sum += share * power[first + index] }
          sum / @size
        end

        # By band, and then by window, from 0 for silence. spread is what counts as loud.
        T::Sig::WithoutRuntime.sig {
          params(rows: T::Array[T::Array[Row]], spread: Float).returns(T::Array[T::Array[Row]])
        }
        def levels(rows, spread:)
          quiet = Math.log(@least)
          share = 1 / (spread * spread)
          rows.map { |windows|
            windows.map { |bands| bands.map { |sum| (Math.log(sum * share + @least) - quiet) / -quiet } }.transpose
          }
        end
      end
    end
  end
end
