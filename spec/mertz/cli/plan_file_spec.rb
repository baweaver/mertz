# typed: false
# frozen_string_literal: true

module Mertz
  class CLI
    RSpec.describe PlanFile do
      include CLIHelpers

      let(:source) { Source.new(title: "a", song: Songs::Midi.read(piano)) }
      let(:draft) { Arranging::Piano::PlanDraft.new(source.song, title: "a", difficulty: :playable).to_s }

      # A plan file with this in it, or none.
      def file(text = nil, **)
        in_folder do |folder|
          path = File.join(folder, "a-plan.yml")
          File.write(path, text) if text
          yield(described_class.new(path, source:, **), path)
        end
      end

      it "goes by what somebody edited, and by any file that was asked for" do
        sealed = Arranging::Piano::Seal.on(draft)
        file(sealed) { |found, _| expect(found.plan).to be_nil }
        file(sealed, named: true) { |found, _| expect(found.plan).not_to be_nil }
        file(sealed.sub("octave: 0", "octave: -1").sub("octave: -2", "octave: -1")) { |found, _|
          expect([found.plan.nil?, found.remark(draft: nil)]).to eq([false, nil])
        }
      end

      it "seals a draft, unless there is more in it than another run would know" do
        file do |found, path|
          found.write(draft, asked: Set["difficulty"])
          expect(Arranging::Piano::Seal.whole?(File.read(path))).to be(true)
        end

        file do |found, path|
          found.write(draft, asked: Set["transpose"])
          expect(File.read(path)).to eq(draft)
        end
      end

      it "writes over nothing but an older draft" do
        edited = draft.sub(/^title: .*/, "title: By hand").sub(/^transpose: .*/, "transpose: 5")
        file(edited) do |found, path|
          found.write(draft, asked: Set[])
          expect(File.read(path)).to eq(edited)
        end

        file(draft) do |found, path|
          found.write(draft, asked: Set[])
          expect(File.read(path)).to eq(Arranging::Piano::Seal.on(draft))
          expect(found.remark(draft:)).to be_nil
        end
      end

      it "remembers how hard a draft was to be" do
        easy = draft.sub("difficulty: playable", "difficulty: 4")
        full = draft.sub("difficulty: playable\n", "")
        found = [easy, full].map { |text| file(Arranging::Piano::Seal.on(text)) { |one, _| one.difficulty } }
        expect(found).to eq([4, :full])
        file(full) { |one, _| expect(one.difficulty).to be_nil }
      end
    end
  end
end
