# typed: false
# frozen_string_literal: true

module Mertz
  module Songs
    RSpec.describe Player do
      def kinds(*names, sound: nil) = names.map { |name| described_class.new(name:, sound:).kind }.uniq

      it "knows singers by what scores call them" do
        names = ["Voice", "Singstimme\nVoice", "CHANT.", "Gesang", "chant:", "Canto", "Soprano ", "Tenor", "Voix"]
        expect(kinds(*names)).to eq([:singer])
      end

      it "knows instruments, also those that are called after a voice" do
        names = ["Violin", "Violoncelle", "Flute", "Flöte", "Haut-bois", "Contrabass", "Tenor Sax", "Soprano Recorder"]
        expect(kinds(*names, sound: 43)).to eq([:instrument])
      end

      it "knows what accompanies" do
        expect(kinds("Pianoforte", "Klavier", "rightHand", "lh", "md:md", "mg:", "Organ", "Harp")).to eq([:keys])
        expect(kinds("Guitar", "guitare nylon", "Lute", "guitar:melody", "Chitarra")).to eq([:plucked])
      end

      it "goes by the sound where the name says nothing, and by the name where a song is played by an oboe" do
        sounds = [0, 24, 52, 40, 68, 46, 48]
        expect(sounds.map { |sound| kinds("Track", sound:).first }).to(
          eq([:keys, :plucked, :singer, :instrument, :instrument, :keys, nil])
        )
        expect(kinds("Voice", sound: 68)).to eq([:singer])
      end

      it "takes a melody for an instrument, unless it sounds like a piano or a guitar" do
        expect([kinds("melStaff"), kinds("Melody", sound: 0), kinds("Melody", sound: 24)]).to(
          eq([[:instrument], [:keys], [:plucked]])
        )
      end

      it "says nothing about names that mean nothing" do
        expect(kinds("upperVoice", "middleVoice", "upper", "Staff-1", "", nil)).to eq([nil])
      end
    end
  end
end
