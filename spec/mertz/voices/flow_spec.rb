# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe Flow do
      let(:tune) {
        [76, 74, 72, 74, 76, 77, 79, 77].each_with_index.map { |pitch, at| [at * 48, at * 48 + 48, pitch] }
      }
      let(:bass) { [45, 40, 45, 40].each_with_index.map { |pitch, at| [at * 96, at * 96 + 96, pitch] } }
      let(:song) {
        Songs::Midi::Song.new(tracks: [tune, bass], tempos: [[0.0, 90.0]], meters: [[0, 4, 4]], keys: [[0.0, 0]])
      }

      # A tab of these notes and no others.
      def tab_of(*tracks)
        played = Songs::Midi::Song.new(tracks:, tempos: song.tempos, meters: song.meters, keys: song.keys)
        Arranging::Converter.new(played, title: "Flow", octaves: false).tab(tuning: "standard")
      end

      it "is whole if every voice sings on" do
        expect(described_class.new(song, tab_of(tune, bass)).score).to(eq(1.0))
      end

      it "counts measures from the pickup" do
        expect(song).to(receive(:measures).and_call_original)
        described_class.new(song, tab_of(tune, bass)).score
      end

      it "drops with every note that leaves a hole in a voice" do
        flow = described_class.new(song, tab_of(tune, bass.values_at(0, 2, 3)))
        expect(flow.steps[:bass]).to(eq(%i[lost lost sung]))
        expect(flow.scores[:tune]).to(eq(1.0))
      end

      it "doesn't mind a voice that is silent, since nobody hears it stop" do
        expect(described_class.new(song, tab_of(tune)).steps[:bass]).to(eq([]))
      end

      it "doesn't let a silent voice have the note that the bass is holding" do
        inner = [[0, 96, 57], [96, 192, 52], [192, 288, 57], [288, 384, 52]]
        held = [[0, 192, 45], [192, 384, 40]]
        long = song.with(tracks: [tune, inner, held])
        flow = described_class.new(long, tab_of(tune, held))
        voices = flow.steps
        expect(voices[:bass]).to(eq(%i[sung]))
        expect(voices[:inner_1]).to(eq([]))
      end

      it "knows a tab in another key" do
        higher = [tune, bass].map { |track|
          track.map { |start, stop, pitch| [start, stop, pitch - 5 + 12 * (track == bass ? 1 : 0)] }
        }
        expect(described_class.new(song, tab_of(*higher)).score).to(eq(1.0))
      end
    end
  end
end
