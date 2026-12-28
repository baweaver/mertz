# typed: false
# frozen_string_literal: true

module Mertz
  module Grading
    RSpec.describe Demand do
      def song(*tracks) = Songs::Midi::Song.new(tracks:, tempos: [[0.0, 60.0]], meters: [[0, 4, 4]], keys: [[0.0, 0]])

      # Triplets up through a chord, over an octave in the bass, as in the first movement of a
      # famous sonata.
      let(:moonlight) do
        triplets = (0...69).flat_map { |bar|
          root = [56, 57, 55, 54, 56, 59][bar / 2 % 6]
          Array.new(12) { |index| [bar * BAR + index * 16, bar * BAR + index * 16 + 16, root + [0, 5, 8][index % 3]] }
        }
        bass = (0...69).flat_map { |bar|
          [37 - bar % 4, 49 - bar % 4].map { |pitch| [bar * BAR, (bar + 1) * BAR, pitch] }
        }
        song(triplets, bass)
      end

      # As many notes, none of which can be foreseen.
      let(:study) do
        random = Random.new(1)
        song(Array.new(966) { |index| [index * 16, index * 16 + 16, random.rand(50..80)] })
      end

      it "asks less of a figure that comes back than of as many new notes" do
        expect(described_class.new(moonlight).level).to(be_between(6, 8.5))
        expect(described_class.new(study).level).to(be > described_class.new(moonlight).level + 1.5)
      end

      it "learns as much from the same music after a pickup" do
        tracks = moonlight.tracks.map { |track| track.map { |start, stop, pitch| [start + 24, stop + 24, pitch] } }
        late = moonlight.with(tracks:).with_pickup(0.5)
        expect(described_class.new(late).to_learn).to(be_within(0.01).of(described_class.new(moonlight).to_learn))
      end

      it "lets a harder piece be harder on a guitar, within reason" do
        easy = song(Array.new(8) { |index| [index * BEAT, (index + 1) * BEAT, 60] })
        ceilings = [easy, moonlight, study].map { |one| described_class.new(one).ceiling }
        expect(ceilings).to(eq(ceilings.sort))
        expect(ceilings).to(all(be_between(3.2, 5.8)))
        expect(ceilings.last).to(be > 5)
      end

      it "keeps more voices the harder the music is" do
        easy = song(Array.new(8) { |index| [index * BEAT, (index + 1) * BEAT, 60] })
        random = Random.new(2)
        symphony = song(Array.new(4000) { |index| [index * 16, index * 16 + 16, random.rand(40..90)] })
        expect([easy, study, symphony].map { |one| described_class.new(one).lines }).to(eq([0, 1, 2]))
      end
    end
  end
end
