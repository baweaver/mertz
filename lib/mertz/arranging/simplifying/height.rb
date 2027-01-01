# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # Which phrases of a tune lie too high up the neck. A few notes past the limit are all
      # right, and a whole phrase of them isn't.
      class Height
        extend T::Sig

        # Anything up to this fret on the first string is fine, and up to FEW_FRETS for a few
        # notes.
        FREE_FRETS = 12
        FEW_FRETS = 15

        # The share of a phrase's notes that may lie between the two.
        FEW = 0.25

        Phrase = T.type_alias { T::Array[Songs::Measure] }

        # lead is the tune, tick => pitch.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, lead: T::Hash[Integer, Integer]).void }
        def initialize(tab, lead:)
          @tab = tab
          @lead = lead
          @lowest = T.let(T.must(tab.tuning.first), Integer)
          @first_string = T.let(T.must(tab.tuning.last), Integer)
        end

        # The phrases of the tune. One that is too high and has no room to come down is cut at
        # shorter breaths, and if that doesn't help, into its measures.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Phrase]) }
        def phrases
          @phrases ||= T.let(
            Voices::Phrases.of(@tab).flat_map { |phrase|
              next [phrase] unless stuck?(phrase)

              parts = Voices::Phrases.of(@tab, long: BEAT, among: phrase)
              parts.flat_map { |part| stuck?(part) ? part.map { |measure| [measure] } : [part] }
            },
            T.nilable(T::Array[Phrase])
          )
        end

        # The phrase that a measure belongs to.
        T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(Phrase) }
        def phrase_of(measure)
          @phrase_of ||= T.let(
            phrases.flat_map { |phrase| phrase.map { |inside| [inside, phrase] } }.to_h,
            T.nilable(T::Hash[Songs::Measure, Phrase])
          )
          @phrase_of.fetch(measure)
        end

        # Whether a phrase should come down an octave, and has the room. limit is a fret on the
        # first string.
        T::Sig::WithoutRuntime.sig { params(phrase: Phrase, limit: Integer).returns(T::Boolean) }
        def comes_down?(phrase, limit:)
          sung = sung_in(phrase)
          !sung.empty? && room?(sung) && too_high?(sung, limit:)
        end

        private

        # Whether it should come down, and can't.
        T::Sig::WithoutRuntime.sig { params(phrase: Phrase).returns(T::Boolean) }
        def stuck?(phrase)
          sung = sung_in(phrase)
          !sung.empty? && !room?(sung) && too_high?(sung, limit: FREE_FRETS)
        end

        T::Sig::WithoutRuntime.sig { params(phrase: Phrase).returns(T::Array[Integer]) }
        def sung_in(phrase)
          first, last = T.must(phrase.first).start, T.must(phrase.last).stop
          @sung ||= T.let({}, T.nilable(T::Hash[[Integer, Integer], T::Array[Integer]]))
          @sung[[first, last]] ||= @lead.filter_map { |tick, pitch| pitch if tick >= first && tick < last }
        end

        T::Sig::WithoutRuntime.sig { params(sung: T::Array[Integer]).returns(T::Boolean) }
        def room?(sung) = T.must(sung.min) - OCTAVE >= @lowest

        # A limit below FREE_FRETS is there for a beginner, and holds for every note.
        T::Sig::WithoutRuntime.sig { params(sung: T::Array[Integer], limit: Integer).returns(T::Boolean) }
        def too_high?(sung, limit:)
          frets = sung.map { |pitch| pitch - @first_string }
          over = frets.count { |fret| fret > limit }
          return over.positive? if limit < FREE_FRETS

          over > FEW * frets.size || T.must(frets.max) > limit + FEW_FRETS - FREE_FRETS
        end
      end
    end
  end
end
