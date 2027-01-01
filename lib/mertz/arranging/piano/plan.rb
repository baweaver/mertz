# typed: strict
# frozen_string_literal: true

require "yaml"

module Mertz
  module Arranging
    module Piano
      # A stretch of a piece that is written in one way, until the next one starts.
      class Section < T::Struct
        extend T::Sig

        # What the notes do:
        #
        #   chords     bells in the bass, and chords under the tune
        #   arpeggio   the tune on the beat, with a broken chord under it
        #   toccata    the hands take turns, so that a chord comes with every onset
        TEXTURES = T.let(%w[chords arpeggio toccata].freeze, T::Array[String])

        # Where it starts, as measure.beat, such as 53.1.5 for beat 1 and a half.
        const :from, String
        const :texture, String

        # How far to move the tune, in octaves. A phrase sounds broken if this changes in
        # the middle of it.
        const :octave, Integer, default: 0

        # The most notes in a chord.
        const :notes, Integer, default: 3

        # Whether chords should be as full as the hand allows, down to the open strings.
        const :full, T::Boolean, default: false
        const :bpm, Float

        # The tempo to reach by the end, for a stretch that speeds up or slows down.
        const :bpm_at_end, T.nilable(Float)

        # The same at one speed.
        T::Sig::WithoutRuntime.sig { params(bpm: Float).returns(Section) }
        def at_tempo(bpm) = Section.new(from:, texture:, octave:, notes:, full:, bpm:)

        # The same from another place on.
        T::Sig::WithoutRuntime.sig { params(from: String).returns(Section) }
        def starting(from) = Section.new(from:, texture:, octave:, notes:, full:, bpm:, bpm_at_end:)
      end

      # The decisions that no rule makes well: the key, where sections start, how each is
      # written, and which octave it is in. It is kept in a file that a person can edit.
      # Mertz picks every note and fingering by rule, so one plan always gives one tab.
      class Plan < T::Struct
        extend T::Sig

        const :title, T.nilable(String)
        const :tuning, String, default: "standard"

        # In semitones.
        const :transpose, Integer, default: 0

        # The hardest the tab may be, from 1 to 10, or a word for it. Notes are left out to get there. Nil is no limit.
        const :difficulty, T.nilable(Difficulty)

        # Measures that may be harder than that, such as 45-52, because they matter most. Mertz
        # looks for the high point itself if this is left out, and an empty list means none.
        const :highlights, T.nilable(T::Array[String])

        # Quarter notes before the first full measure.
        const :pickup, Float, default: 0.0

        # The tracks in the file that each hand plays, counted from 0.
        const :right, T::Array[Integer]
        const :left, T::Array[Integer]
        const :sections, T::Array[Section]

        # Places where a chord is only the sound of a bell, and becomes a single bass.
        const :bells, T::Array[String], default: []

        # Dynamics and words, such as {"at" => "14.1", "dynamic" => "mf"}.
        const :cues, T::Array[T::Hash[String, String]], default: []

        T::Sig::WithoutRuntime.sig { returns(T.nilable(T::Array[T::Range[Integer]])) }
        def passages = highlights&.map { |place| Plan.measures(place) }

        # The same with what somebody asked for in its place. bpm is one tempo for all of it.
        T::Sig::WithoutRuntime.sig do
          params(
            tuning: T.nilable(String),
            transpose: T.nilable(Integer),
            bpm: T.nilable(Float)
          )
            .returns(Plan)
        end
        def overruled(tuning: nil, transpose: nil, bpm: nil)
          but(
            tuning: tuning || self.tuning(),
            transpose: transpose || self.transpose(),
            sections: bpm ? sections.map { |section| section.at_tempo(bpm) } : sections
          )
        end

        # The same with another pickup. That moves every barline, so each place gets the name that it has then.
        T::Sig::WithoutRuntime.sig { params(pickup: Float, song: Songs::Midi::Song).returns(Plan) }
        def with_pickup(pickup, song:)
          before = TwoHands.new(song.with_pickup(self.pickup()), right:, left:)
          after = TwoHands.new(song.with_pickup(pickup), right:, left:)
          renamed = T.let(
            -> (place) { after.place_of(before.tick_at(place)) },
            T.proc.params(place: String).returns(String)
          )
          but(
            pickup:,
            sections: sections.map { |section| section.starting(renamed.(section.from)) },
            bells: bells.map(&renamed),
            cues: cues.map { |cue| {**cue, "at" => renamed.(cue.fetch("at"))} },
            highlights: passages&.map { |numbers|
              numbers.minmax.uniq.map { |number| renamed.("#{number}.1").to_i }.join("-")
            }
          )
        end

        private

        T::Sig::WithoutRuntime.sig do
          params(
            tuning: String,
            transpose: Integer,
            pickup: Float,
            sections: T::Array[Section],
            bells: T::Array[String],
            cues: T::Array[T::Hash[String, String]],
            highlights: T.nilable(T::Array[String])
          )
            .returns(Plan)
        end
        def but(
          tuning: self.tuning(),
          transpose: self.transpose(),
          pickup: self.pickup(),
          sections: self.sections(),
          bells: self.bells(),
          cues: self.cues(),
          highlights: self.highlights()
        )
          Plan.new(
            title:,
            tuning:,
            transpose:,
            difficulty:,
            highlights:,
            pickup:,
            right:,
            left:,
            sections:,
            bells:,
            cues:
          )
        end

        class << self
          extend T::Sig

          # Measures such as 45-52, or just 45.
          T::Sig::WithoutRuntime.sig { params(place: String).returns(T::Range[Integer]) }
          def measures(place)
            first, last = place.match(/\A(\d+)(?:-(\d+))?\z/)&.captures
            numbers = Integer(first, 10)..Integer(last || first, 10) if first
            raise Error, "#{place} isn't measures such as 45-52" unless numbers&.any?

            numbers
          end

          # The other way around.
          T::Sig::WithoutRuntime.sig { params(numbers: T::Range[Integer]).returns(String) }
          def place_of(numbers) = numbers.minmax.uniq.join("-")

          T::Sig::WithoutRuntime.sig { params(path: String).returns(Plan) }
          def load(path)
            raise Error, "#{path}: no such file" unless File.file?(path)

            parse(File.read(path))
          rescue Error => e
            raise Error, "#{path}: #{e.message.delete_prefix("#{path}: ")}"
          end

          T::Sig::WithoutRuntime.sig { params(text: String).returns(Plan) }
          def parse(text)
            fields = YAML.safe_load(text)
            raise Error, "a plan is a list of settings" unless fields.is_a?(Hash)

            check(fields, names: props.keys, needed: %w[right left sections])
            plan = T.unsafe(self).new(**converted(fields))
            check_numbers(plan)
            plan
          rescue Psych::SyntaxError, TypeError => e
            raise Error, "can't read the plan: #{e.message.lines.first&.strip}"
          end

          private

          # YAML's values as the types that the settings have.
          T::Sig::WithoutRuntime.sig { params(fields: T::Hash[String, T.untyped]).returns(T::Hash[Symbol, T.untyped]) }
          def converted(fields)
            {
              **fields.transform_keys(&:to_sym),
              sections: fields["sections"].map { |section| read_section(section) },
              pickup: fields["pickup"].to_f,
              bells: Array(fields["bells"]).map(&:to_s),
              highlights: fields["highlights"]&.map(&:to_s),
              difficulty: difficulty_from(fields["difficulty"]),
              cues: Array(fields["cues"]).map { |cue| cue.transform_values(&:to_s) }
            }
          end

          # A number, or one of the words. What is neither fails as a number does.
          T::Sig::WithoutRuntime.sig { params(value: T.untyped).returns(T.untyped) }
          def difficulty_from(value) = DIFFICULTY_WORDS.find { |word| word.to_s == value } || value

          T::Sig::WithoutRuntime.sig { params(fields: T::Hash[String, T.untyped]).returns(Section) }
          def read_section(fields)
            check(fields, names: Section.props.keys, needed: %w[from texture bpm])
            unless Section::TEXTURES.include?(fields["texture"])
              raise Error, "texture can be #{Section::TEXTURES.join(", ")}"
            end

            fields = {
              **fields,
              "from" => fields["from"].to_s,
              "bpm" => fields["bpm"].to_f,
              "bpm_at_end" => fields["bpm_at_end"]&.to_f
            }
            T.unsafe(Section).new(**fields.transform_keys(&:to_sym))
          end

          # Catches numbers that no tab can have.
          T::Sig::WithoutRuntime.sig { params(plan: Plan).void }
          def check_numbers(plan)
            levels = Grading::Grade::LEVELS
            level = plan.difficulty
            if level.is_a?(Integer) && !levels.cover?(level)
              raise Error, "difficulty goes from #{levels.begin} to #{levels.end}"
            end

            raise Error, "pickup can't be less than 0" if plan.pickup.negative?

            tempos = plan.sections.flat_map { |section| [section.bpm, section.bpm_at_end] }
            raise Error, "bpm has to be more than 0" unless tempos.compact.all?(&:positive?)
          end

          # Catches a misspelled setting, which would otherwise do nothing.
          T::Sig::WithoutRuntime.sig do
            params(
              fields: T::Hash[String, T.untyped],
              names: T::Array[Symbol],
              needed: T::Array[String]
            )
              .void
          end
          def check(fields, names:, needed:)
            unknown = fields.keys - names.map(&:to_s)
            raise Error, "there is no setting called #{unknown.join(", ")}" if unknown.any?

            missing = needed.reject { |name| fields[name] }
            raise Error, "#{missing.join(", ")} is missing" if missing.any?
          end
        end
      end
    end
  end
end
