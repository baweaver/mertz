# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # Which octave each note under a tune goes to, so that what belongs together stays together.
      #
      # Between a tune and a bass there is seldom room for all that two hands play. When every inner
      # note looked for room by itself, a figure that came back came back in other octaves, one note in ten of them, and
      # nobody could follow it.
      # So each note asks those around it, near in time and in pitch, where they are. They settle on an
      # octave together, and a note that has no room there is left out.
      class Places
        extend T::Sig

        # Where a note may go: octave => what that costs it by itself. Nothing means that it has no room anywhere.
        Choices = T.type_alias { T::Hash[Integer, Float] }

        # In ticks and semitones: how far a note looks around.
        NEAR = BAR
        CLOSE = 7

        # In ticks: notes this near to each other are one figure, and should go up where it went up.
        FIGURE = BEAT

        # In ticks and semitones: the next note of a figure belongs to it, though it leaps. Without that a broken
        # chord fell apart into those of its notes that lay close, and half as many figures again went in zigzag.
        NEXT = T.let(BEAT / 2, Integer)
        LEAP = OCTAVE

        # What it costs a note to be in another octave than all those around it, and to be left out.
        APART = 60.0
        OUT = 30.0

        # The same note again counts so many times as much as another one.
        AGAIN = 3.0

        # What it costs that a figure goes down where it went up.
        CROSSED = 12.0

        # After so many rounds of asking hardly any note moves.
        ROUNDS = 8

        # notes come in order of time, as they were written. keep are the places of those that stay if they can.
        T::Sig::WithoutRuntime.sig { params(notes: Line, choices: T::Array[Choices], keep: T::Set[Integer]).void }
        def initialize(notes, choices:, keep: Set.new)
          @keep = keep
          @notes = notes
          @choices = choices
          @around = T.let(
            Common::Surroundings.along(notes, at: notes.map(&:start), within: NEAR) { |one, other|
              near = (one.start - other.start).abs.between?(1, NEXT) ? LEAP : CLOSE
              (one.pitch - other.pitch).abs <= near
            },
            Common::Surroundings[Sounding]
          )
        end

        # An octave for each note, or nil for one that is left out.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T.nilable(Integer)]) }
        def call
          places = opening
          ROUNDS.times do
            before = places.dup
            # Each note sees where the others are by now, so that two don't swap for ever.
            @around.ask { |note, near, index| places[index] = settle(note, near:, index:, places:) }
            break if places == before
          end

          places
        end

        private

        # To begin with, where the most of those around it could go too. A note that can't go there waits.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T.nilable(Integer)]) }
        def opening
          @around.ask do |_, near, index|
            own = @choices.fetch(index)
            all = [own, *near.map { |other| @choices.fetch(other) }]
            best = all.flat_map(&:keys).uniq.min_by { |octave|
              shut = all.count { |choices| !choices.key?(octave) }
              [own.fetch(octave, 0.0) + APART * shut / all.size, octave.abs, octave]
            }
            best if best && own.key?(best)
          end
        end

        T::Sig::WithoutRuntime.sig do
          params(note: Sounding, near: T::Array[Integer], index: Integer, places: T::Array[T.nilable(Integer)])
            .returns(T.nilable(Integer))
        end
        def settle(note, near:, index:, places:)
          votes, all = votes_of(note, near:, places:)
          prices = @choices.fetch(index).map { |octave, own|
            apart = all.zero? ? 0.0 : APART * (all - votes.fetch(octave, 0.0)) / all
            [own + apart + CROSSED * crossed(note, near:, places:, octave:), octave.abs, octave]
          }
          cost, _, octave = prices.min
          octave if cost && (cost <= OUT || @keep.include?(index))
        end

        # Octave => how much is for it, and all of the votes.
        T::Sig::WithoutRuntime.sig do
          params(note: Sounding, near: T::Array[Integer], places: T::Array[T.nilable(Integer)])
            .returns([T::Hash[Integer, Float], Float])
        end
        def votes_of(note, near:, places:)
          votes = T.let(Hash.new(0.0), T::Hash[Integer, Float])
          near.each do |other|
            octave = places.fetch(other) or next
            votes[octave] = votes.fetch(octave, 0.0) + (@notes.fetch(other).pitch == note.pitch ? AGAIN : 1.0)
          end

          [votes, votes.values.sum(0.0)]
        end

        # The share of the notes of its figure that it would go past.
        T::Sig::WithoutRuntime.sig do
          params(note: Sounding, near: T::Array[Integer], places: T::Array[T.nilable(Integer)], octave: Integer)
            .returns(Float)
        end
        def crossed(note, near:, places:, octave:)
          figure = near.select { |other|
            places.fetch(other) && (@notes.fetch(other).start - note.start).abs <= FIGURE
          }
          return 0.0 if figure.empty?

          here = note.pitch + OCTAVE * octave
          figure
            .count { |other|
              away = @notes.fetch(other)
              up = away.pitch <=> note.pitch
              !up.zero? && (away.pitch + OCTAVE * places.fetch(other).to_i <=> here) != up
            }
            .fdiv(figure.size)
        end
      end
    end
  end
end
