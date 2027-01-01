# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # What is in one bar of a staff.
    class Contents
      extend T::Sig

      # The white key on the middle line under each clef, counted from the lowest C.
      MIDDLE_LINES = T.let(
        {
          "G2" => 34,
          "G1" => 36,
          "F4" => 22,
          "F3" => 24,
          "F5" => 20,
          "C1" => 32,
          "C2" => 30,
          "C3" => 28,
          "C4" => 26,
          "C5" => 24,
          "G2_8b" => 27,
          "G2_8a" => 41,
          "G2_15b" => 20,
          "G2_15a" => 48,
          "F4_8b" => 15,
          "F4_8a" => 29,
          "F4_15b" => 8,
          "F4_15a" => 36
        }.freeze,
        T::Hash[String, Integer]
      )

      # The order in which a key adds its sharps. Flats come the other way round.
      SHARPS = "FCGDAEB"

      # Lines over or under notes that move them by octaves.
      OCTAVES = T.let(
        {"octave_8a" => 1, "octave_8b" => -1, "octave_15a" => 2, "octave_15b" => -2}.freeze,
        T::Hash[String, Integer]
      )

      REPEATED = T.let(%w[mRpt multiRpt].freeze, T::Array[String])

      T::Sig::WithoutRuntime.sig { returns(Setting) }
      attr_reader :setting

      T::Sig::WithoutRuntime.sig { returns(T::Array[Event]) }
      attr_reader :events

      T::Sig::WithoutRuntime.sig { returns(Mark) }
      attr_reader :bar

      # signs are the marks of the bar with what the second model says about them, without those that aren't real. before
      # is what held until now, and space the distance between two lines.
      T::Sig::WithoutRuntime.sig {
        params(signs: T::Array[[Mark, Reading]], bar: Mark, before: Setting, space: Float).void
      }
      def initialize(signs, bar:, before:, space:)
        @signs = T.let(signs.sort_by { |mark, _| mark.x }, T::Array[[Mark, Reading]])
        @bar = bar
        @space = space
        @setting = T.let(setting_after(before), Setting)
        @events = T.let(
          Accidentals.new(@signs, space:).apply(timed.map { |mark, reading| event(mark, reading) }),
          T::Array[Event]
        )
      end

      # What holds after it, since a clef may change in the middle.
      T::Sig::WithoutRuntime.sig { returns(Setting) }
      def after
        clef = later_clefs.last
        clef ? Setting.new(key: setting.key, meter: setting.meter, clef: clef.last) : setting
      end

      # Whether a sign with this name or of this family is in it.
      T::Sig::WithoutRuntime.sig { params(name: String).returns(T::Boolean) }
      def any?(name) = @signs.any? { |_, reading| [reading.name, reading.family].include?(name) }

      # The marks of a family, with their names.
      T::Sig::WithoutRuntime.sig { params(family: String).returns(T::Array[[Mark, Reading]]) }
      def of(family) = @signs.select { |_, reading| reading.family == family }

      # Whether it only says to play the bar before it again.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def repeats_last? = events.empty? && REPEATED.any? { |family| any?(family) }

      private

      # A clef that the bar begins with. A key and a meter have to be printed, since the model also says them where there
      # are none.
      T::Sig::WithoutRuntime.sig { params(before: Setting).returns(Setting) }
      def setting_after(before)
        opening = @signs.find { |mark, _| mark.equal?(@bar) }&.last&.opening
        clef = opening&.clef.to_s
        Setting.new(
          key: (opening&.key if any?("keySig")) || before.key,
          clef: MIDDLE_LINES.key?(clef) ? clef : before.clef,
          meter: (opening&.meter if any?("meterSig")) || before.meter
        )
      end

      # Notes and rests. Grace notes take no time of their own, and are left out.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Mark, Reading]]) }
      def timed
        @timed ||= T.let(
          @signs.select { |_, reading| reading.family == "rest" || reading.family == "note" && !reading.grace },
          T.nilable(T::Array[[Mark, Reading]])
        )
      end

      # Clefs after the first note, with where they are.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Float, String]]) }
      def later_clefs
        first = timed.first&.first&.x or return []
        clefs = of("clef").map { |mark, reading| [mark.x, reading.kind] }
        clefs.select { |x, clef| x > first && MIDDLE_LINES.key?(clef) }
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark, reading: Reading).returns(Event) }
      def event(mark, reading)
        clef = later_clefs.reverse.find { |x, _| x < mark.x }&.last || setting.clef
        key = MIDDLE_LINES.fetch(clef) + reading.place + octaves(mark) * Event::STEPS.size
        alteration = reading.alteration
        alteration = in_key(T.must(Event::STEPS[key % Event::STEPS.size])) if alteration.is_a?(Symbol)
        Event.new(mark:, reading:, key:, alteration:, tuplet: reading.tuplet, tied: reading.tied)
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark).returns(Integer) }
      def octaves(mark)
        over = of("octave").find { |line, _| mark.x.between?(line.box.left - @space, line.box.right + @space) }
        over ? OCTAVES.fetch(over.last.name, 0) : 0
      end

      # Semitones that the key moves a note by.
      T::Sig::WithoutRuntime.sig { params(step: String).returns(Integer) }
      def in_key(step)
        key = setting.key
        order = key.positive? ? SHARPS : SHARPS.reverse
        T.must(order[0, key.abs]).include?(step) ? key <=> 0 : 0
      end
    end
  end
end
