# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    class Oddities
      # Music comes back, often in another octave or a fifth away. Where a measure differs from all the others like it
      # in one place, and most of those are the same there, that is likely a slip. What a composer varies differs in more
      # than one place, or comes back itself.
      #
      # It goes by the tune, and by all of the notes where none is marked. A recording knows better than the other
      # measures, so with a witness there is nothing to say.
      class Recurrence < Search
        # Ticks from the barline => pitches, from low to high.
        Bar = T.type_alias { T::Hash[Integer, T::Array[Integer]] }

        # How alike two measures are, from 0 to 1, and how many semitones the second one has to go up.
        Pair = T.type_alias { [Float, Integer] }

        # Semitones above an octave between things that count as the same: nothing, or a fifth up or down. Other
        # distances are mostly sequences, which change a note here and there to stay in the key.
        AWAY = T.let([0, 5, 7].freeze, T::Array[Integer])

        # What a measure has in common with one like it, and what one of its neighbors has with the same neighbor of
        # that. These and the next two were chosen on 81 pieces. There, 5 places in 1000 measures of music as it is
        # written are taken for slips, and as many in 79 others.
        ALIKE = 0.6

        # The fewest measures like it, and the share of them that agree about a place.
        FEWEST = 3
        AGREE = 0.6

        # Notes and pitches in a measure that is enough of its own to be known again.
        NOTES = 5
        PITCHES = 3

        # So many others that have a note too make it no accident.
        VOUCH = 2

        # Notes that make a marked tune.
        SUNG = 12

        # How sure to be of it.
        SLIP = 0.6

        T::Sig::WithoutRuntime.sig { override.returns(T::Array[Oddity]) }
        def call = witness ? [] : bars.each_index.filter_map { |index| slip(index) }

        # Whether the measures like it have the same note there.
        T::Sig::WithoutRuntime.sig { params(oddity: Oddity).returns(T::Boolean) }
        def vouched?(oddity)
          index = measures.index { |measure| measure.include?(oddity.tick) }
          return false if witness || index.nil?

          place = oddity.tick - T.must(measures[index]).start
          pitch = oddity.pitch
          wanted = pitch ? [pitch] : full(index).fetch(place, [])
          others(index).count { |other|
            (wanted.map { |one| one - up(index, other) } - full(other).fetch(place, [])).empty?
          } >= VOUCH
        end

        private

        T::Sig::WithoutRuntime.sig { returns(T::Array[Songs::Measure]) }
        def measures = @measures ||= T.let(moments.map(&:measure).uniq(&:start), T.nilable(T::Array[Songs::Measure]))

        # What is compared.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Bar]) }
        def bars
          @bars ||= T.let(
            begin
              sung = moments.count { |one| one.notes.any?(&:tune) } >= SUNG
              written { |note| note.tune || !sung }
            end,
            T.nilable(T::Array[Bar])
          )
        end

        # Everything in a measure.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Bar) }
        def full(index)
          @full ||= T.let(written { true }, T.nilable(T::Array[Bar]))
          T.must(@full[index])
        end

        T::Sig::WithoutRuntime.sig {
          params(blk: T.proc.params(note: Note).returns(T::Boolean)).returns(T::Array[Bar])
        }
        def written(&blk)
          inside = moments.group_by { |one| one.measure.start }
          measures.map { |measure|
            struck = inside.fetch(measure.start).to_h { |one|
              [one.tick - measure.start, one.notes.select(&blk).map(&:pitch).sort]
            }
            struck.reject { |_, pitches| pitches.empty? }
          }
        end

        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T.nilable(Oddity)) }
        def slip(index)
          theirs = others(index).map { |other| raised(T.must(bars[other]), by: up(index, other)) }
          return if theirs.size < FEWEST || !known?(theirs)

          mine = T.must(bars[index])
          alone = alone(mine, theirs:)
          usual = alone.filter_map { |place| agreed(theirs, place:) }
          return if alone.empty? || usual.size < alone.size

          said(index, places: alone, mine: alone.map { |place| mine.fetch(place, []) }, usual:)
        end

        T::Sig::WithoutRuntime.sig { params(bar: Bar, by: Integer).returns(Bar) }
        def raised(bar, by:) = bar.transform_values { |pitches| pitches.map { |pitch| pitch + by } }

        # The place where a measure has what none of the others have. Two next to each other are one, as when a note
        # comes late, and there is none if it differs in more.
        T::Sig::WithoutRuntime.sig { params(mine: Bar, theirs: T::Array[Bar]).returns(T::Array[Integer]) }
        def alone(mine, theirs:)
          places = [mine, *theirs].flat_map(&:keys).uniq.sort
          found = places.each_index.reject { |at|
            theirs.any? { |bar| bar[T.must(places[at])] == mine[T.must(places[at])] }
          }
          found.any? && T.must(found.last) - T.must(found.first) <= 1 ? found.map { |at| T.must(places[at]) } : []
        end

        # Whether they have enough in them to be told from any other measure.
        T::Sig::WithoutRuntime.sig { params(theirs: T::Array[Bar]).returns(T::Boolean) }
        def known?(theirs)
          theirs.sum { |bar| bar.values.sum(&:size) } >= NOTES *
            theirs.size &&
            T.must(theirs.first).values.flatten.uniq.size >= PITCHES
        end

        # What most of them have in a place, or nil if they differ.
        T::Sig::WithoutRuntime.sig {
          params(theirs: T::Array[Bar], place: Integer).returns(T.nilable(T::Array[Integer]))
        }
        def agreed(theirs, place:)
          pitches, times = T.must(theirs.map { |bar| bar.fetch(place, []) }.tally.max_by(&:last))
          pitches if times >= [AGREE * theirs.size, FEWEST].max
        end

        T::Sig::WithoutRuntime.sig {
          params(
            index: Integer,
            places: T::Array[Integer],
            mine: T::Array[T::Array[Integer]],
            usual: T::Array[T::Array[Integer]]
          )
            .returns(Oddity)
        }
        def said(index, places:, mine:, usual:)
          measure = T.must(measures[index])
          kind, pitch = told(mine, usual)
          tick = measure.start + T.must(places.first)
          stop = moments.find { |one| one.tick > tick }&.tick || measure.stop
          number = measure.number
          Oddity.new(kind:, measure: number, last_measure: number, tick:, stop:, pitch:, sure: SLIP)
        end

        # What happened, and to which note.
        T::Sig::WithoutRuntime.sig {
          params(mine: T::Array[T::Array[Integer]], usual: T::Array[T::Array[Integer]])
            .returns([Symbol, T.nilable(Integer)])
        }
        def told(mine, usual)
          moved = (T.must(mine.first) & T.must(usual.last)) | (T.must(mine.last) & T.must(usual.first))
          return [:shifted, moved.first] if mine.size > 1 && moved.any?

          mine, usual = mine.flatten, usual.flatten
          return [:missing, (usual - mine).first] if mine.size < usual.size

          [mine.size > usual.size ? :extra : :changed, (mine - usual).first]
        end

        # The measures that are like one, where the music around them is too.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Array[Integer]) }
        def others(index)
          @others ||= T.let({}, T.nilable(T::Hash[Integer, T::Array[Integer]]))
          @others[index] ||= bars.each_index.select { |other|
            other != index && alike?(index, other) && [-1, 1].any? { |by| alike?(index + by, other + by) }
          }
        end

        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(T::Boolean) }
        def alike?(one, other)
          [one, other].all? { |index| index.between?(0, bars.size - 1) } && pair(one, other).first >= ALIKE
        end

        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(Integer) }
        def up(one, other) = pair(one, other).last

        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(Pair) }
        def pair(one, other)
          @pairs ||= T.let({}, T.nilable(T::Hash[[Integer, Integer], Pair]))
          @pairs[[one, other]] ||= compared(one, other)
        end

        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(Pair) }
        def compared(one, other)
          mine, theirs = T.must(bars[one]), T.must(bars[other])
          sizes = [mine, theirs].sum { |bar| bar.values.sum(&:size) }
          return [0.0, 0] if T.must(measures[one]).length != T.must(measures[other]).length || sizes.zero?

          ups = theirs.flat_map { |place, pitches|
            mine.fetch(place, []).product(pitches).map { |to, from| to - from }
          }
          up, same = ups.select { |by| AWAY.include?(by % OCTAVE) }.tally.max_by { |by, times| [times, -by.abs] }
          [2.0 * same.to_i / sizes, up.to_i]
        end
      end
    end
  end
end
