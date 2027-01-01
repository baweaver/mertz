# typed: strict
# frozen_string_literal: true

require "cgi"

module Mertz
  module Tabs
    # Draws the tune of one or more tabs over their accompaniment, one tab above the other, so that
    # they can be compared by eye. Each is on the same scale.
    class Contour
      extend T::Sig

      # A tab as the data that Data writes, and what to call it.
      class Version < T::Struct
        const :name, String
        const :tab, T::Hash[Symbol, T.untyped]
      end

      # Pixels.
      WIDTH = 1400
      HEIGHT = 460
      LEFT = 80
      RIGHT = 20
      TOP = 90
      BOTTOM = 40
      TUNE = 14
      OTHER = 8

      COLORS = T.let(%w[#B45309 #0F766E #1D4ED8 #7E22CE].freeze, T::Array[String])
      GRAY = "#C4C9D1"
      LINE = "#DDDDDD"
      INK = "#444444"

      T::Sig::WithoutRuntime.sig { params(versions: T::Array[Version], measures: T.nilable(T::Range[Integer])).void }
      def initialize(versions, measures: nil)
        @versions = versions
        @numbers = T.let(measures || (0..), T::Range[Integer])
        pitches = versions.map { |version| notes_of(version).map { |note| note[:pitch] } }
        raise Error, "There are no notes in those measures" if pitches.any?(&:empty?)

        @lowest = T.let(pitches.map(&:min), T::Array[Integer])
        @span = T.let(pitches.map { |one| one.max - one.min }.max + 1, Integer)
      end

      # An SVG image.
      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s
        height = HEIGHT * @versions.size
        rows = @versions.each_index.map { |index| row(index) }
        "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 #{WIDTH} #{height}\" font-family=\"Helvetica, Arial, sans-serif\">\n" +
          "<rect width=\"#{WIDTH}\" height=\"#{height}\" fill=\"#FFFFFF\"/>\n#{rows.join("\n")}\n</svg>\n"
      end

      private

      T::Sig::WithoutRuntime.sig { params(version: Version).returns(T::Array[T::Hash[Symbol, T.untyped]]) }
      def measures_of(version) = version.tab[:measures].select { |measure| @numbers.cover?(measure[:number]) }

      # Every note with the tick it starts at.
      T::Sig::WithoutRuntime.sig { params(version: Version).returns(T::Array[T::Hash[Symbol, T.untyped]]) }
      def notes_of(version)
        measures = measures_of(version)
        return [] if measures.empty?

        inside = (measures.fetch(0)[:start]...measures.fetch(-1)[:stop])
        steps = version.tab[:steps].select { |step| inside.cover?(step[:at]) }
        steps.flat_map { |step|
          step[:notes].map { |note| {**note, at: step[:at], stop: [note[:stop], inside.end].min} }
        }
      end

      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(String) }
      def row(index)
        version = T.must(@versions[index])
        color = T.must(COLORS[index % COLORS.size])
        tune, others = notes_of(version).partition { |note| note[:tune] }
        [
          "<text x=\"24\" y=\"#{index * HEIGHT + 50}\" font-size=\"30\" fill=\"#{color}\">#{CGI.escapeHTML(version.name)}</text>",
          *measures_of(version).map { |measure| barline(measure, index:) },
          *others.map { |note| bar(note, index:, color: GRAY, thick: OTHER) },
          path(tune, index:, color:),
          *tune.map { |note| bar(note, index:, color:, thick: TUNE) }
        ].join("\n")
      end

      T::Sig::WithoutRuntime.sig { params(tick: Integer, index: Integer).returns(Float) }
      def across(tick, index:)
        measures = measures_of(T.must(@versions[index]))
        first, last = measures.fetch(0)[:start], measures.fetch(-1)[:stop]
        (LEFT + (WIDTH - LEFT - RIGHT) * (tick - first).fdiv(last - first)).round(1).to_f
      end

      T::Sig::WithoutRuntime.sig { params(pitch: Integer, index: Integer).returns(Float) }
      def down(pitch, index:)
        room = HEIGHT - TOP - BOTTOM
        (index * HEIGHT + TOP + room * (1 - (pitch - T.must(@lowest[index])).fdiv(@span))).round(1).to_f
      end

      T::Sig::WithoutRuntime.sig { params(measure: T::Hash[Symbol, T.untyped], index: Integer).returns(String) }
      def barline(measure, index:)
        x, top = across(measure[:start], index:), index * HEIGHT + TOP
        bottom = (index + 1) * HEIGHT - BOTTOM
        "<line x1=\"#{x}\" x2=\"#{x}\" y1=\"#{top}\" y2=\"#{bottom}\" stroke=\"#{LINE}\"/>" +
          "<text x=\"#{x + 4}\" y=\"#{bottom + 22}\" font-size=\"18\" fill=\"#{INK}\">#{measure[:number]}</text>"
      end

      T::Sig::WithoutRuntime.sig {
        params(note: T::Hash[Symbol, T.untyped], index: Integer, color: String, thick: Integer).returns(String)
      }
      def bar(note, index:, color:, thick:)
        x = across(note[:at], index:)
        wide = [across(note[:stop], index:) - x - 2, thick / 2].max.round(1)
        y = (down(note[:pitch], index:) - thick / 2.0).round(1)
        "<rect x=\"#{x}\" y=\"#{y}\" width=\"#{wide}\" height=\"#{thick}\" rx=\"#{thick / 2}\" fill=\"#{color}\"/>"
      end

      T::Sig::WithoutRuntime.sig {
        params(tune: T::Array[T::Hash[Symbol, T.untyped]], index: Integer, color: String).returns(String)
      }
      def path(tune, index:, color:)
        points = tune.map { |note| "#{across(note[:at], index:)},#{down(note[:pitch], index:)}" }
        "<polyline fill=\"none\" stroke=\"#{color}\" stroke-width=\"3\" points=\"#{points.join(" ")}\"/>"
      end
    end
  end
end
