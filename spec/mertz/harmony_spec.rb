# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe ChordFinder do
    def names(score) = ChordFinder.new(score).measures.map { |harmony| harmony.chord.to_s }

    it "names block chords and broken ones" do
      expect(
        names(score(["C3+E3+G3+C4:4"], ["B2+D3+F3+G3:4"], ["A2:1 C3:1 E3:1 A3:1"]))
      )
        .to eq(%w[C G7/B Am])
    end

    it "follows the opening of the first cello suite" do
      bars = [
        "G2 D3 B3 A3 B3 D3 B3 D3",
        "G2 E3 C4 B3 C4 E3 C4 E3",
        "G2 F#3 C4 B3 C4 F#3 C4 F#3",
        "G2 G3 B3 A3 B3 G3 B3 G3"
      ]
      music = score(
        *bars.map { |bar|
          [(bar.split * 2).map { |name| "#{name}:1/4" }.join(" ")]
        },
        fifths: 1
      )
      expect(names(music)).to eq(%w[G C/G F#dim G])
    end

    it "hears a change inside a bar" do
      music = score(["C3+E3+G3:2 G2+B2+D3+F3:2"])
      expect(ChordFinder.new(music).changes.map { |harmony| harmony.chord.to_s }).to eq(%w[C G7])
    end

    it "names the notes a chord doesn't explain" do
      music = score(["C4:1 D4:1 E4:1 F4:1/2 E4:1/2", "C3+G3:4"])
      kinds = ChordFinder
        .new(music)
        .measures
        .first
        .embellishments
        .to_h { |extra| [extra.note.pitch.to_s, extra.kind] }
      expect(kinds).to eq("D4" => :passing, "F4" => :neighbor)
    end
  end

  RSpec.describe Key do
    it "comes from the notes" do
      scale = "A3 B3 C4 D4 E4 D4 C4 B3".split.map { |name| "#{name}:1/2" }.join(" ")
      expect(Key.of(score([scale], ["A3+C4+E4:4"]).notes).to_s).to eq("A minor")
    end
  end

  RSpec.describe KeyAdvisor do
    it "ranks keys with open strings first" do
      advice = KeyAdvisor.new(Score.new(fixture("minuet.musicxml")))
      expect(advice.home.to_s).to eq("G major")
      expect(
        advice.placements(limit: 3).map { |placement| placement.key.to_s }
      )
        .to include("A major")
    end
  end

  RSpec.describe Blender do
    let(:blender) { Blender.new }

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
        Voicing.new(chord: chord(name.delete("/")), shape: held, missing: [], cost: 0.0)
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

  RSpec.describe RuleOfTheOctave do
    it "puts a chord on each step, up and down" do
      up = RuleOfTheOctave.harmonize([0, 2, 4, 5, 7, 9, 11, 0], key: Key.parse("C")).join(" ")
      down = RuleOfTheOctave.harmonize([0, 11, 9, 7, 5, 4, 2, 0], key: Key.parse("C")).join(" ")
      expect(up).to eq("C G7/D C/E Dm7/F G F/A G7/B C")
      expect(down).to eq("C G/B D7/A G G7/F C/E G7/D C")
    end
  end

  RSpec.describe VoiceLeading do
    it "moves each voice as little as possible" do
      moves = VoiceLeading.moves(from: midis("C3 E3 G3 C4"), to: midis("B2 D3 G3 B3"))
      expect(moves.map(&:semitones)).to eq([-1, -2, 0, -1])
    end

    it "hears parallel fifths" do
      expect(VoiceLeading.parallel?(from: midis("C3 G3"), to: midis("D3 A3"))).to be(true)
      expect(VoiceLeading.parallel?(from: midis("C3 G3"), to: midis("D3 F3"))).to be(false)
    end
  end

  RSpec.describe Thinner do
    it "keeps the outside and the tritone" do
      expect(Thinner.thin(midis("G2 D3 F3 G3 B3 D4 G4")).kept).to eq(midis("G2 F3 B3 G4"))
      expect { Thinner.thin(midis("C2 E3 C5")) }.to raise_error(Error, /outer notes/)
    end
  end
end
