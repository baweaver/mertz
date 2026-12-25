# typed: strict
# frozen_string_literal: true

require "yaml"

module Mertz
  module Arranging
    module Piano
      # A stretch of a piece that is written in one way, until the next one starts.
      class Section < T::Struct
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

        # The hardest the tab may be, from 1 to 10. Notes are left out to get there.
        const :difficulty, T.nilable(Integer)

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

        sig { returns(T.nilable(T::Array[T::Range[Integer]])) }
        def passages = highlights&.map { |place| Plan.measures(place) }

        class << self
          extend T::Sig

          # Measures such as 45-52, or just 45.
          sig { params(place: String).returns(T::Range[Integer]) }
          def measures(place)
            first, last = place.match(/\A(\d+)(?:-(\d+))?\z/)&.captures
            raise Error, "#{place} isn't measures such as 45-52" unless first

            Integer(first, 10)..Integer(last || first, 10)
          end

          # The other way around.
          sig { params(numbers: T::Range[Integer]).returns(String) }
          def place_of(numbers) = numbers.minmax.uniq.join("-")

          sig { params(path: String).returns(Plan) }
          def load(path)
            raise Error, "#{path}: no such file" unless File.file?(path)

            parse(File.read(path))
          rescue Error => e
            raise Error, "#{path}: #{e.message.delete_prefix("#{path}: ")}"
          end

          sig { params(text: String).returns(Plan) }
          def parse(text)
            fields = YAML.safe_load(text)
            raise Error, "a plan is a list of settings" unless fields.is_a?(Hash)

            check(fields, names: props.keys, needed: %w[right left sections])
            T.unsafe(self).new(**converted(fields))
          rescue Psych::SyntaxError, TypeError => e
            raise Error, "can't read the plan: #{e.message.lines.first&.strip}"
          end

          private

          # YAML's values as the types that the settings have.
          sig { params(fields: T::Hash[String, T.untyped]).returns(T::Hash[Symbol, T.untyped]) }
          def converted(fields)
            {
              **fields.transform_keys(&:to_sym),
              sections: fields["sections"].map { |section| read_section(section) },
              pickup: fields["pickup"].to_f,
              bells: Array(fields["bells"]).map(&:to_s),
              highlights: fields["highlights"]&.map(&:to_s),
              cues: Array(fields["cues"]).map { |cue| cue.transform_values(&:to_s) }
            }
          end

          sig { params(fields: T::Hash[String, T.untyped]).returns(Section) }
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

          # Catches a misspelled setting, which would otherwise do nothing.
          sig do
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
