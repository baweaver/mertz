# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      RSpec.describe Octaves do
        # Measures of a tune, each with its pitches spread out evenly, or nil for a rest. The tune breathes for a
        # moment before each barline.
        def changes(*measures, under: [])
          notes = measures.each_with_index.flat_map { |pitches, bar|
            length = BAR / [pitches.to_a.size, 1].max
            pitches.to_a.each_with_index.map { |pitch, index|
              start = bar * BAR + index * length
              [start, start + length - (index == pitches.size - 1 ? 4 : 0), pitch]
            }
          }
          piece = Piece.of(blank_song.with(tracks: [notes, under]), title: "x", tune: :top)
          described_class.new(piece.voices, measures: piece.measures, shift: 0, lowest: 40).changes
        end

        it "lifts a tune that was written high" do
          line = -> (pitch) { [Sounding.new(start: 0, stop: BAR, pitch:)] }
          expect([60, 69, 79].map { |pitch| described_class.lift(line.call(pitch)) }).to(eq([0, 0, 3]))
        end

        it "doesn't break the line for one fast measure" do
          slow, fast = [52, 60, 64, 60], [67, 80] * 8
          expect(changes(slow, slow, fast, slow, slow)).to(eq([[0, 0]]))
        end

        it "puts what comes back in the octave that it had" do
          theme, high = [[60] * 4] * 8, [[88] * 4] * 4
          expect(changes(*theme, nil, *high, nil, *theme.first(4), nil, *high).map(&:last)).to(eq([0, -1, 0, -1]))
        end

        it "doesn't change in the middle of a measure because a figure over it stops there" do
          tune = (0...12).map { |at| [at * BEAT, (at + 1) * BEAT, [64, 67][at % 2]] }
          over = (0..5 * BEAT).step(BEAT).map { |at| [at + 24, at + 48, 88] }
          piece = Piece.of(blank_song.with(tracks: [tune, over]), title: "x", tune: :line)
          octaves = described_class.new(
            piece.voices,
            measures: piece.measures,
            shift: 0,
            lowest: 40,
            over: over.to_set { |start, _, pitch| [start, pitch] }
          )
          textures = piece.voices.tune.map(&:start).select { |tick| octaves.send(:new_texture?, tick) }
          expect(textures).to(eq([0, 2 * BAR]))
        end

        it "comes at a leap rather than between two notes that are a step apart" do
          low, high = [[52, 64, 60, 76]] * 4, [[88] * 4] * 4
          leap, step = [81, 78].map { |first| changes(*low, [first, 86, 88, 88], *high).map(&:first) }
          expect(leap).to(include(4 * BAR))
          expect(step).not_to(include(4 * BAR))
        end

        it "may change after a low bell, where the answer to it begins, though there is no rest" do
          turn = -> (bell) {
            tune = [
              [0, BAR, bell],
              *[73, 76, 75, 74].each_with_index.map { |pitch, at|
                [BAR + at * BEAT, BAR + (at + 1) * BEAT, pitch]
              }
            ]
            piece = Piece.of(blank_song.with(tracks: [tune, []]), title: "x", tune: :line)
            described_class.new(piece.voices, measures: piece.measures, shift: 0, lowest: 40).send(:turn_at, BAR)
          }
          expect([turn.call(49), turn.call(69)]).to(eq([described_class::AT_REST, described_class::ANYWHERE]))
        end

        it "doesn't change between two notes a step apart with a short rest between them" do
          joined = -> (rest) {
            tune = [[0, BEAT, 78], [BEAT + rest, 2 * BEAT + rest, 77]]
            piece = Piece.of(blank_song.with(tracks: [tune, []]), title: "x", tune: :line)
            octaves = described_class.new(piece.voices, measures: piece.measures, shift: 0, lowest: 40)
            octaves.send(:joined?, piece.voices.tune.last)
          }
          expect([BEAT / 2, BEAT].map(&joined)).to(eq([true, false]))
        end

        it "leaves room for an accompaniment that can't go any lower" do
          tune = [[68, 71, 78, 71]] * 4
          bass = Array.new(16) { |beat| [beat * BEAT, (beat + 1) * BEAT, 45] }
          expect([changes(*tune), changes(*tune, under: bass)]).to(eq([[[0, -1]], [[0, 0]]]))
        end

        it "doesn't let a climax sink below what leads up to it" do
          rise = [52, 52, 52, 70]
          expect(changes(rise, rise, nil, [80] * 3)).to(eq([[0, 0]]))
        end
      end
    end
  end
end
