# typed: false
# frozen_string_literal: true

module Mertz
  module Harmonizing
    RSpec.describe Blender do
      # One for all of them. It remembers the voicings of each chord, and most of these ask for the same few.
      before(:context) { @blender = Blender.new }

      attr_reader :blender

      def blend(from, to, **options) = blender.blend(from: chord(from), to: chord(to), **options)

      {
        applied_dominant: %w[C A7/C# Dm],
        leading_tone_diminished: %w[C C#dim7 Dm],
        chromatic_line: %w[C Caug Am],
        bass_run: %w[C C/B Am],
        tritone_substitute: %w[Dm7 Db7 C]
      }.each do |strategy, route|
        it "joins #{route.first} to #{route.last} by #{strategy}" do
          expect(
            blend(route.first, route.last, only: [strategy]).first.chords.map(&:to_s)
          )
            .to eq(route)
        end
      end

      it "joins C to Am by its ii and V" do
        route = blend("C", "Am", only: [:two_five]).first.chords.map { |found|
          found.to_s.sub("E7/B", "E7")
        }
        expect(route).to eq(%w[C Bm7b5 E7 Am])
      end

      it "prepares a suspension and resolves it down" do
        before, held, after = blend("G7", "C", only: [:suspension]).first.voicings.map(&:midis)
        late = (before & held) - after
        expect(late.size).to eq(1)
        expect(after & [late.first - 1, late.first - 2]).not_to be_empty
      end

      %w[C G7 Am Em].permutation(2).each do |from, to|
        it "offers playable routes from #{from} to #{to}" do
          routes = blend(from, to)
          expect(routes.size).to be >= 4
          routes.each do |route|
            expect([route.chords.first, route.chords.last].map(&:to_s)).to eq([from, to])
            route.voicings.each { |voicing| expect(board).to be_playable(voicing.midis) }
          end
        end
      end

      it "notices a seventh that doesn't resolve" do
        # F4 on top of the G7 can fall to the E4 of the first C. The second has no E4.
        voicings = {"G7" => "3x0x01", "C" => "x3x010", "C/" => "x3201x"}.map do |name, shape|
          held = board.parse_shape(shape)
          Guitar::Voicing.new(chord: chord(name.delete("/")), shape: held, missing: [], cost: 0.0)
        end

        from, resolved, stuck = voicings
        ignored = [resolved, stuck].map { |to| blender.send(:unresolved, from:, to:) }
        expect(ignored.last).to be > ignored.first
      end

      it "keeps the shapes it was given" do
        shapes = %w[x32010 xx0231].map { |shape| board.parse_shape(shape) }
        route = blend(
          "C",
          "Dm",
          only: [:applied_dominant],
          from_shape: shapes[0],
          to_shape: shapes[1]
        )
          .first
        expect(
          [route.voicings.first, route.voicings.last].map { |voicing| voicing.shape.to_s }
        )
          .to eq(%w[x32010 xx0231])
      end

      it "keeps a tritone substitution out of a baroque piece" do
        expect(
          blend("G", "C", style: :baroque).map { |route| route.strategy.name }
        )
          .not_to include(:tritone_substitute)
      end
    end
  end
end
