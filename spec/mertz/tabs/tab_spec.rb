# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Tab do
      it "writes the notes it plays as MIDI" do
        notes = [[0, 48, 45], [48, 96, 60], [96, 144, 64]]
        expect(Songs::Midi.quantise(Songs::Midi.read(tab_of(notes).midi).notes).first).to eq(notes)
      end
    end
  end
end
