# typed: false
# frozen_string_literal: true

module Mertz
  module Songs
    RSpec.describe TempoWords do
      # Forty measures of quarter notes. Each tempo is given by its measure, from 1.
      def said(tempos, words: [])
        notes = Array.new(160) { |beat| [beat * BEAT, (beat + 1) * BEAT, 60] }
        changes = tempos.map { |measure, bpm| [(measure - 1) * BAR, bpm.to_f] }
        song = blank_song.with(tracks: [notes], tempos: changes, words:)
        described_class.new(song).call.map { |tick, word| [tick.fdiv(BAR) + 1, word] }
      end

      it "says where it starts to get faster, once for all the steps" do
        expect(said({1 => 60, 9 => 63, 10 => 66, 11 => 70})).to(eq([[9, "accel."]]))
      end

      it "says where it slows down and comes back" do
        tempos = {1 => 60, 9 => 80, 20 => 75, 20.5 => 65, 22 => 80, 30 => 60}
        expect(said(tempos)).to(eq([[9, "più mosso"], [20, "rit."], [22, "a tempo"], [30, "Tempo I"]]))
      end

      it "takes one slower measure for a ritardando, and what stays slower for a new tempo" do
        expect(said({1 => 60, 9 => 50, 10 => 60})).to(eq([[9, "rit."], [10, "a tempo"]]))
        expect(said({1 => 60, 9 => 50})).to(eq([[9, "meno mosso"]]))
      end

      it "is silent about a held note, about what nobody hears, and about a tempo that somebody played" do
        expect(said({1 => 60, 9 => 20, 9.2 => 60})).to(be_empty)
        expect(said({1 => 60, 9 => 61, 10 => 60})).to(be_empty)
        expect(said((1..40).to_h { |measure| [measure, 60 + measure % 7 * 3] })).to(be_empty)
      end

      it "leaves it to the score where that says so itself" do
        expect(said({1 => 60, 9 => 63, 10 => 70}, words: [[8 * BAR, "poco accel."]])).to(be_empty)
      end

      it "reaches a tab, with the number that the change ends at" do
        notes = Array.new(80) { |beat| [beat * BEAT, (beat + 1) * BEAT, 60 + beat % 3] }
        tempos = [[0, 60.0], [4 * BAR, 62.0], [4 * BAR + BEAT, 65.0], [5 * BAR, 68.0]]
        tab = Arranging::Converter.call(blank_song.with(tracks: [notes], tempos:), title: "study", tuning: "standard")
        expect(tab.markings.cues.map { |cue| [cue.tick, cue.words] }).to(eq([[4 * BAR, "accel."]]))
        expect(tab.tempo_marks.map(&:last)).to(eq([60.0, 68.0]))
      end
    end
  end
end
