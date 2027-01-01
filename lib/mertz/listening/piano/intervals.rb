# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    class Piano
      # Finds the notes of each key from how good every pair of a beginning and an end would be.
      #
      # Source
      # - Y. Yan, F. Cwitkowitz and Z. Duan, "Skipping the Frame-Level: Event-Based Piano Transcription With
      #   Neural Semi-CRFs", 2021. https://proceedings.neurips.cc/paper/2021/hash/ac53fab47b547a0d47b77e424cf119ba-Abstract.html
      # - Y. Yan and Z. Duan, "Scoring Time Intervals Using Non-Hierarchical Transformer for Automatic Piano
      #   Transcription", 2024, for this version. https://arxiv.org/abs/2404.09466
      #
      # Method
      # Notes of one key can't overlap, though one may start where the last one ends. Of all the ways to choose
      # them the best has the most points altogether. From the end backwards, the best way to go on from a moment
      # is either to wait or to play a note until some later moment, and then to go on from there in the best way.
      #
      # Why it was chosen
      # It is how the model was trained. A recognizer that says for each moment whether a key sounds leaves it to
      # rules to make notes of that, which is where a long note breaks in two. Here a note is one decision.
      module Intervals
        extend T::Sig

        Interval = T.type_alias { [Integer, Integer] }

        # A 32-bit number.
        BYTES = 4

        # The best way on from every moment, and the points of a note that is over at once, both by key.
        class Ways < T::Struct
          extend T::Sig

          const :ends, T::Array[T::Array[T.nilable(Integer)]]
          const :single, T::Array[T::Array[Float]]

          # The notes of every key. from says where to begin with each.
          T::Sig::WithoutRuntime.sig { params(from: T::Array[Integer]).returns(T::Array[T::Array[Interval]]) }
          def follow(from:) = from.each_with_index.map { |at, key| Intervals.follow(ends, single, key:, from: at) }
        end

        # points has them as raw numbers, by end, beginning and key. from says where to begin with each key.
        T::Sig::WithoutRuntime.sig {
          params(points: String, size: Integer, keys: Integer, from: T.nilable(T::Array[Integer]))
            .returns(T::Array[T::Array[Interval]])
        }
        def self.in(points, size:, keys:, from: nil)
          ways(points, size:, keys:).follow(from: from || Array.new(keys, 0))
        end

        # The part of it that takes long, and doesn't depend on where to begin.
        T::Sig::WithoutRuntime.sig { params(points: String, size: Integer, keys: Integer).returns(Ways) }
        def self.ways(points, size:, keys:)
          single = Array.new(size) { |at| row(points, at, at, size:, keys:) }
          Ways.new(ends: best_ends(points, single, size:, keys:), single:)
        end

        T::Sig::WithoutRuntime.sig {
          params(points: String, last: Integer, first: Integer, size: Integer, keys: Integer)
            .returns(T::Array[Float])
        }
        def self.row(points, last, first, size:, keys:)
          T.cast(T.unsafe(points).unpack("e#{keys}", offset: (last * size + first) * keys * BYTES), T::Array[Float])
        end

        # Where a note that starts at each moment should end, by key, or nil if there should be none.
        T::Sig::WithoutRuntime.sig {
          params(points: String, single: T::Array[T::Array[Float]], size: Integer, keys: Integer)
            .returns(T::Array[T::Array[T.nilable(Integer)]])
        }
        def self.best_ends(points, single, size:, keys:)
          totals = Array.new(size)
          totals[size - 1] = single.fetch(size - 1).map { |much| [much, 0.0].max }
          ends = Array.new(size) { Array.new(keys) }
          (size - 2).downto(0) do |first|
            best = totals[first + 1].dup
            (first + 1...size).each { |last|
              found = row(points, last, first, size:, keys:)
              compare(best, ends[first], last:, found:, after: totals[last])
            }
            totals[first] = best.each_with_index.map { |much, key| much + [single.dig(first, key).to_f, 0.0].max }
          end

          ends
        end

        # Takes a note that ends there wherever it is better than what is best so far.
        T::Sig::WithoutRuntime.sig {
          params(best: T.untyped, ends: T.untyped, last: Integer, found: T.untyped, after: T.untyped).void
        }
        def self.compare(best, ends, last:, found:, after:)
          key = 0
          count = best.size
          while key < count
            much = found[key] + after[key]
            if much > best[key]
              best[key] = much
              ends[key] = last
            end

            key += 1
          end
        end

        T::Sig::WithoutRuntime.sig {
          params(
            ends: T::Array[T::Array[T.nilable(Integer)]],
            single: T::Array[T::Array[Float]],
            key: Integer,
            from: Integer
          )
            .returns(T::Array[Interval])
        }
        def self.follow(ends, single, key:, from:)
          found = T.let([], T::Array[Interval])
          at = from
          while at < ends.size
            found << [at, at] if single.dig(at, key).to_f.positive?
            last = ends.dig(at, key)
            found << [at, last] if last
            at = last || at + 1
          end

          found
        end
      end
    end
  end
end
