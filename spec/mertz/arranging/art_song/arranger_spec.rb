# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module ArtSong
      RSpec.describe Arranger do
        def arrange(midi, **options)
          Arranger.new(midi, title: "test song", rules: true, **options).call.tab
        end

        it "makes the same playable solo every time" do
          tab = arrange(song)
          expect(arrange(song).musicxml).to eq(tab.musicxml)
          in_folder do |folder|
            path = File.join(folder, "song.musicxml")
            File.write(path, tab.musicxml)
            expect(Judging::Audit.new(path).impossible).to be_empty
          end
        end

        # What is struck at a place such as 3.1, as frets from the low E.
        def frets_at(tab, measure:)
          step = tab.steps.find { |candidate| candidate.tick == (measure - 1) * BAR }
          frets = Array.new(6, "x")
          step.shape.places.each { |_, string, fret| frets[string] = fret.to_s }
          frets.join(" ")
        end

        it "plays a chord chosen by hand" do
          tab = arrange(song, edits: {"grips" => {"4.1" => "x 0 2 2 1 0"}})
          expect(frets_at(tab, measure: 4)).to eq("x 0 2 2 1 0")
        end

        it "says so when a chord chosen by hand changes the tune" do
          made = Arranger.new(song, title: "test", edits: {"grips" => {"4.1" => "x 0 2 2 1 0"}}).call
          expect(made.log).to include(/measure 4: tune note D4 becomes E4/)
        end

        it "tolls a bell where it is told to" do
          bell = {"from" => 7, "to" => 7, "beats" => [1, 3], "pitch" => Guitar::LOW_E, "alone_from" => 7}
          tab = arrange(song, edits: {"bell" => bell})
          struck = tab.steps.select { |step| step.shape.pitches.include?(Guitar::LOW_E) }.map(&:tick)
          expect(struck).to include(6 * BAR, 6 * BAR + HALF)
        end

        it "won't remove the tune" do
          expect { arrange(song, edits: {"remove" => ["3.1"]}) }.to raise_error(Error, /3.1.*tune/)
        end

        it "prints dynamics and words, and adds harmonics" do
          expression = {
            "cues" => [{"at" => 3.1, "dynamic" => "mf", "words" => "dolce"}],
            "harmonics" => [{"at" => 8.4, "pitch" => Guitar::HIGH_E}]
          }
          page = arrange(song, expression:).musicxml
          expect(page).to include("<mf/>", "dolce", "<harmonic>")
        end

        it "keeps the introduction of a finished version" do
          in_folder do |folder|
            path = File.join(folder, "finished.musicxml")
            finished = arrange(song)
            File.write(path, finished.musicxml)
            again = arrange(song, intro_from: path)
            before = [finished, again].map { |tab|
              tab.steps.select { |step| step.tick < 2 * BAR }.map { |step| step.shape.pitches }
            }
            expect(before.last).to eq(before.first)
          end
        end

        it "says which songs it can't take" do
          expect { arrange(midi_file([[0, 48, 60]])) }.to raise_error(Error, /three tracks/)
          expect { arrange(song(meter: [3, 2])) }.to raise_error(Error, %r{4/4})
        end
      end
    end
  end
end
