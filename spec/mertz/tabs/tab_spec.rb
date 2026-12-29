# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Tab do
      it "writes the notes it plays as MIDI" do
        notes = [[0, 48, 45], [48, 96, 60], [96, 144, 64]]
        expect(Songs::Midi.quantise(Songs::Midi.read(tab_of(notes).midi).notes).first).to eq(notes)
      end

      it "writes the dynamics of its cues as MIDI" do
        song = blank_song.with(tracks: [[[0, 192, 60], [192, 384, 62]]], dynamics: [[[0, "p"], [192, "ff"]]])
        tab = Arranging::Converter.call(song, title: "x", tuning: "standard")
        sequence = MIDI::Sequence.new
        sequence.read(StringIO.new(tab.midi))
        struck = sequence.tracks.flat_map(&:events).grep(MIDI::NoteOn)
        expect(struck.map(&:velocity)).to eq(Songs::Dynamics::USUAL.values_at("p", "ff"))
      end

      def page_of(song, **) = REXML::Document.new(
        Arranging::Converter.call(song, title: "x", tuning: "standard", **).musicxml
      )

      # C and G are one voice on the page, and the first of them goes on under the second.
      it "says in MusicXML how much longer a note rings than it is written" do
        song = blank_song.with(tracks: [[[0, 192, 60], [48, 192, 67]]])
        notes = page_of(song, octaves: false).get_elements("//note[pitch]")
        expect(notes.map { |note| [note.elements["duration"].text, note.attributes["release"]] }).to(
          include(["48", "144"])
        )
        expect(notes.last.attributes["release"]).to be_nil
      end

      it "puts what comes after the music in the last measure" do
        tab = tab_of([[0, 48, 45], [192, 240, 60]])
        expect(tab.measure_at(10_000)).to eq(tab.measures.last)
      end

      it "writes a tempo exactly, under a marker with a whole number" do
        page = page_of(blank_song.with(tracks: [[[0, 960, 64]]], tempos: [[0.0, 60.5], [480.0, 90.0]]))
        expect(page.elements["//sound"].attributes["tempo"]).to eq("60.5")
        expect(page.elements["//per-minute"].text).to eq("60")
      end

      it "keeps a dynamic for every voice if the next measure is shorter" do
        notes = Array.new(12) { |at| [67, 45].map { |pitch| [at * 48, at * 48 + 48, pitch] } }.flatten(1)
        meters = [[0, 4, 4], [192, 1, 4], [240, 4, 4]]
        page = page_of(blank_song.with(tracks: [notes], meters:, dynamics: [[[0, "p"], [48, "ff"]]]))
        loud = page.get_elements("//direction[direction-type/dynamics/ff]")
        expect(loud.map { |mark| mark.elements["voice"].text }).to eq(%w[1 2])
      end

      # The second measure of 5/8 starts in the middle of a quarter note.
      it "leaves every note where it is in an excerpt" do
        # Triplets, then sixteenths and thirty-seconds, then triplets.
        ticks = [96, 112, 128, 144, 150, 156, 162, 168, 180, 192, 208, 224, 240]
        notes = ticks.each_cons(2).map.with_index { |(start, stop), at| [start, stop, 60 + at % 5] }
        song = blank_song.with(tracks: [notes], meters: [[0, 5, 8]])
        tab = Arranging::Converter.call(song, title: "x", tuning: "standard")
        part = tab.excerpt(2..2)
        expect(part.steps.map(&:tick)).to(
          eq(tab.steps.map(&:tick).select { |tick| tick.between?(120, 239) }.map { |tick| tick - 120 })
        )
      end

      it "writes triplets without ties after a pickup of an eighth" do
        notes = [[0, 24, 64], *Array.new(24) { |at| [24 + at * 16, 40 + at * 16, 60 + at % 5] }]
        document = REXML::Document.new(tab_of(notes, pickup: 0.5).musicxml)
        expect(document.get_elements("//tie")).to be_empty
        expect(document.get_elements("//time-modification").size).to eq(24)
      end

      it "keeps its pickup in a song made from it" do
        tab = tab_of([[0, 24, 64], [24, 216, 65]], pickup: 0.5)
        expect(tab.song([]).pickup).to eq(24)
        expect(tab.fingered.measures.map(&:number)).to eq([0, 1])
      end
    end
  end
end
