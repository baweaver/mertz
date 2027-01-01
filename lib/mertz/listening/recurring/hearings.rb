# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Recurring
      # Puts all the times that a measure was heard together.
      #
      # Source
      # - M. Mauch, K. Noland and S. Dixon, "Using Musical Structure to Enhance Automatic Chord Transcription",
      #   2009. https://ismir2009.ismir.net/proceedings/PS2-7.pdf
      #
      # Method
      # Measures that are alike, and whose neighbors are alike, go into one group, the most alike first, as long as all
      # of both groups are alike on average. Then every note counts by how surely it was heard on average, where a
      # measure that didn't hear it says no. What is sure enough is what all of the group have. What one of them heard
      # clearly stays there. A measure that comes back in another key is moved to the key of the first, and what they have
      # is moved back.
      #
      # Why it was chosen
      # A song says the same thing again and again, and a recording is heard anew each time, so it comes out in as many
      # ways. Mauch and others averaged the verses of 125 songs before they wrote down the chords. That got more of them
      # right in 74 songs of 100, and every verse came out the same. In Repeats each measure asks a few others and
      # then decides for itself, so two that should be the same still differ. Here they decide once.
      #
      # What is different
      # They compare chords, for whole passages of 12 to 128 beats. This compares notes, one measure at a time.
      class Hearings
        extend T::Sig

        # How alike the measures of a group are on average.
        ALIKE = 0.45

        # The part of the hearings that have to have a note for it to be one.
        ENOUGH = T.let(Repeats::HEARD, Float)

        Bar = T.type_alias { Repeats::Bar }
        Group = T.type_alias { T::Array[Integer] }

        # bars has everything that was heard, faint or not.
        T::Sig::WithoutRuntime.sig { params(bars: T::Array[Bar], repeats: Repeats, lengths: T::Array[Integer]).void }
        def initialize(bars, repeats:, lengths:)
          @bars = bars
          @repeats = repeats
          @lengths = lengths
        end

        # The measures that are the same, where there is more than one.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Group]) }
        def groups
          @groups ||= T.let(
            begin
              groups = @bars.each_index.map { |index| [index] }
              likenesses.sort_by { |pair, much| [-much, pair] }.each { |(one, other), _| join(groups, one, other) }
              groups.uniq.select { |group| group.size > 1 }.map(&:sort)
            end,
            T.nilable(T::Array[Group])
          )
        end

        # What every measure of a group has, by its place in the song: what they heard together, and what it heard
        # clearly by itself, such as another bass under the same tune. least is how sure all of them have to be of a
        # note together.
        T::Sig::WithoutRuntime.sig { params(least: Float).returns(T::Hash[Integer, Bar]) }
        def together(least: ENOUGH)
          groups.each_with_object({}) do |group, found|
            sure = sure_of(group).select { |_, much| much >= least }
            group.each do |index|
              shared = moved(sure, by: -up(group, index)).to_h { |place, much|
                [place, mark(place, index:, sure: much)]
              }
              found[index] = shared.merge(clear(index)) { |_, one, other| one.sure > other.sure ? one : other }
            end
          end
        end

        private

        # Two measures, the first one first, and how alike they and those around them are.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[[Integer, Integer], Float]) }
        def likenesses
          @likenesses ||= T.let(
            begin
              pairs = @bars.each_index.flat_map { |other| (0...other).map { |one| [one, other] } }
              pairs.to_h { |one, other| [[one, other], likeness(one, other)] }.select { |_, much| much >= ALIKE }
            end,
            T.nilable(T::Hash[[Integer, Integer], Float])
          )
        end

        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(Float) }
        def likeness(one, other)
          much = @repeats.alike(one, other)
          @lengths[one] != @lengths[other] || much < ALIKE ? 0.0 : (much + @repeats.around(one, other)) / 2
        end

        # Makes one group of two, if all of both are alike on average. groups has the group of each measure.
        T::Sig::WithoutRuntime.sig { params(groups: T::Array[Group], one: Integer, other: Integer).void }
        def join(groups, one, other)
          mine, theirs = T.must(groups[one]), T.must(groups[other])
          return if mine.equal?(theirs)

          pairs = mine.flat_map { |a| theirs.map { |b| [a, b] } }
          if pairs.sum(0.0) { |a, b| likenesses[a < b ? [a, b] : [b, a]] || 0.0 } < ALIKE * pairs.size
            return
          end

          both = mine + theirs
          both.each { |index| groups[index] = both }
        end

        # What a measure is sure enough of by itself.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Bar) }
        def clear(index) = T.must(@bars[index]).select { |_, mark| mark.sure >= Repeats::SURE }

        # How sure they are on average, where one that didn't hear a note says no.
        T::Sig::WithoutRuntime.sig { params(group: Group).returns(T::Hash[Repeats::Place, Float]) }
        def sure_of(group)
          group.each_with_object(Hash.new(0.0)) { |index, sure|
            heard = T.must(@bars[index]).transform_values(&:sure)
            moved(heard, by: up(group, index)).each { |place, much| sure[place] += much / group.size }
          }
        end

        # Semitones from a measure up to the first of its group.
        T::Sig::WithoutRuntime.sig { params(group: Group, index: Integer).returns(Integer) }
        def up(group, index) = @repeats.up(group.fetch(0), index)

        T::Sig::WithoutRuntime.sig {
          params(sure: T::Hash[Repeats::Place, Float], by: Integer).returns(T::Hash[Repeats::Place, Float])
        }
        def moved(sure, by:) = sure.transform_keys { |tick, pitch| [tick, pitch + by] }

        T::Sig::WithoutRuntime.sig {
          params(place: Repeats::Place, index: Integer, sure: Float).returns(Repeats::Mark)
        }
        def mark(place, index:, sure:)
          own = T.must(@bars[index])[place] || Repeats::Mark.new(sure: 0.0)
          own.with(sure: sure >= ENOUGH ? [sure, Repeats::HEARD].max : sure)
        end
      end
    end
  end
end
