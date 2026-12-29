# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe WithinGrade do
        # A tune over a bass on every beat, and a note on the eighths between them.
        def running(beats: 0...16, bass: true)
          notes = beats.flat_map { |beat|
            at = beat * BEAT
            [([at, at + 48, 45] if bass), [at, at + 48, 67 + beat % 5], [at + 24, at + 48, 57]].compact
          }
          lead = beats.to_h { |beat| [beat * BEAT, 67 + beat % 5] }
          song = blank_song.with(tracks: [notes])
          Converter.new(song, title: "x", octaves: false).tab(
            tuning: "standard",
            markings: Tabs::Markings.new(lead:)
          )
        end

        def name_of(way)
          return :"least#{way.least}" if way.running? && !way.apart

          way.apart ? :"#{way.pace}_in_turns" : way.pace
        end

        let(:full) { running }

        # Which way is taken where each makes a tab of this grade, and all that were tried. busy are those that give the
        # hand no rest, and any other way is much too hard.
        def search(grades, busy: [])
          tabs = grades.to_h { |name, grade| [name, [running, grade]] }
          tabs.default = [full, 9.0]
          allow(Grading::Abrsm).to(receive(:estimate)) { |tab|
            tabs.values.find { |one, _| one.equal?(tab) }&.last || tabs.default.last
          }
          allow(Settling).to(receive(:needed?)) { |tab| busy.any? { |name| tabs[name].first.equal?(tab) } }
          tried = []
          found = described_class
            .new(full, most: 3.0) { |_, way|
              tried << name_of(way)
              tabs[name_of(way)].first
            }
            .call
          [tabs.find { |_, (tab, _)| tab.equal?(found) }&.first, tried.uniq]
        end

        it "takes the fullest version with the rhythm of the piece that is below the grade" do
          expect(search({least4: 5.0, least3: 6.0, least2: 6.5, least1: 7.2}).first).to(eq(:least2))
        end

        it "doesn't make what has more than a version that is too hard" do
          expect(search({written_in_turns: 6.9})).to(eq([:written_in_turns, %i[least4 written_in_turns]]))
        end

        it "would rather be half a grade harder than lose the rhythm" do
          expect(search({least4: 7.6, written_in_turns: 7.4, beats: 6.0}).first).to(eq(:written_in_turns))
          expect(search({least4: 7.6, written_in_turns: 7.5, beats: 6.0}).first).to(eq(:beats))
        end

        it "plays on the eighths before it only plays on the beats" do
          expect(search({eighths_in_turns: 6.0, beats: 5.0}).first).to(eq(:eighths_in_turns))
        end

        it "gives the hand a rest before anything else" do
          expect(search({least4: 6.0, beats: 6.5}, busy: [:least4]).first).to(eq(:beats))
        end

        it "comes as near as it can if nothing is below the grade" do
          expect(search({written_in_turns: 8.5, beats_in_turns: 7.8}).first).to(eq(:beats_in_turns))
        end

        # What is taken if every version is the same one, and would be easy enough.
        def taken(version)
          allow(Grading::Abrsm).to(receive(:estimate)) { |tab| tab.equal?(version) ? 5.0 : 9.0 }
          described_class.new(full, most: 3.0) { version }.call
        end

        it "takes nothing that lost its tune or its bass" do
          expect(taken(running)).not_to(be_nil)
          expect(taken(running(beats: 0...12))).to(be_nil)
          expect(taken(running(bass: false))).to(be_nil)
        end

        it "stays harder where only the tune could still go" do
          less = running(beats: 0...15)
          allow(Grading::Abrsm).to(receive(:estimate)) { |tab| tab.equal?(less) ? 5.0 : 9.0 }
          found = described_class.new(full, most: 5.0) { |ceiling, _| ceiling < 4.5 ? less : full }.call
          expect(found).to(equal(full))
        end

        it "leaves a little for what the finish adds" do
          grade = described_class.new(full, most: 9.0, hardest: 8.5) { full }
          allow(Grading::Abrsm).to(receive(:estimate).and_return(8.4, 8.48))
          expect([running, running].map { |tab| grade.within?(tab) }).to(eq([true, false]))
        end
      end
    end
  end
end
