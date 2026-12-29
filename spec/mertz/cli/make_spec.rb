# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe CLI::Make do
    include CLIHelpers

    # What a tab says about itself: its text, and as a score.
    def tab = File.read("a.txt") + File.read("a.musicxml")

    def make_tab(*options) = run("a.mid", *options, "-o", "a.txt", "-o", "a.musicxml")

    # Makes a tab of a song with an option, and yields it with what was printed.
    def with_option(contents, *options)
      in_folder do |folder|
        Dir.chdir(folder) do
          File.binwrite("a.mid", contents)
          status, printed, problem = make_tab(*options)
          expect([status, problem]).to(eq([0, ""]))
          yield(tab, printed)
        end
      end
    end

    describe "with an option for music that has to be arranged" do
      {
        %w[--tuning drop-d] => /Tuning: D A D G B E/,
        %w[--transpose 3] => /Transposed: \+3/,
        %w[--bpm 77] => /tempo="77"/,
        %w[--pickup 1] => /<measure [^>]*number="0"/,
        %w[--key E] => %r{<fifths>4</fifths>},
        %w[--difficulty full] => /\|10-11-12-10-\|/
      }.each do |options, shown|
        it "does what #{options.join(" ")} asks for, whether there is a plan or not" do
          with_option(piano) do |plain, _|
            expect(plain).not_to match(shown)
            plan = File.read("a-plan.yml")
            make_tab(*options)
            expect(tab).to match(shown)
            expect(File.read("a-plan.yml")).to eq(plan)

            File.delete("a-plan.yml")
            make_tab(*options)
            expect(tab).to match(shown)
          end
        end
      end

      it "arranges a tune the same way, whether there is a plan or not" do
        with_option(piano, "--tune", "top") do |fresh, _|
          expect(File.exist?("a-plan.yml")).to be(false)
          make_tab
          expect(tab).not_to eq(fresh)
          expect(make_tab("--tune", "top")[1]).not_to include("Followed")
          expect(tab).to eq(fresh)
        end
      end

      it "follows the plan as it was once the options are gone" do
        with_option(piano) do |plain, _|
          make_tab("--transpose", "3", "--bpm", "50")
          make_tab
          expect(tab).to eq(plain)
        end
      end

      it "goes by a plan only once somebody has changed it" do
        with_option(piano) do |plain, _|
          plan = File.read("a-plan.yml")
          expect(make_tab[1]).to include("To change how, edit a-plan.yml")
          expect(make_tab[1]).not_to include("Followed", "anew")
          File.write("a-plan.yml", plan.sub(/^transpose: .*/, "transpose: 4"))
          expect(make_tab[1]).to include("Followed a-plan.yml")
          expect(tab).to include("Transposed: +4")
          expect(tab).not_to eq(plain)
        end
      end

      it "knows its own plans from before they had a seal" do
        with_option(piano) do |plain, _|
          old = File.read("a-plan.yml").sub(Arranging::Piano::Seal::PLACE, "").sub(/^difficulty: playable\n/, "")
          File.write("a-plan.yml", old)
          expect(make_tab[1]).not_to include("Followed", "has no difficulty")
          expect(tab).to eq(plain)
          File.write("a-plan.yml", old.sub("notes: 3", "notes: 2"))
          expect(make_tab[1]).to include("Followed a-plan.yml", "full version")
        end
      end

      it "keeps to the difficulty that a plan was drafted for" do
        with_option(piano, "--difficulty", "1") do |easy, _|
          expect(make_tab[1]).to include("a-plan.yml asks for difficulty 1.")
          expect(tab).to eq(easy)
        end
      end

      it "says so if a draft from before stands in the way of a better arrangement" do
        broken = [58, 63, 67, 70].cycle.first(48).each_with_index.map { |pitch, at| [at * 12, at * 12 + 12, pitch] }
        tune = [79, 76, 77, 74, 75, 77].cycle.first(24).each_with_index.map { |pitch, at|
          [at * 24, at * 24 + 24, pitch]
        }
        song = midi_file(tune, broken + Array.new(6) { |half| [half * 96, half * 96 + 96, 27] })
        with_option(song) do |found, _|
          File.write("a-plan.yml", Arranging::Piano::PlanDraft.new(Songs::Midi.read(song), title: "a").to_s)
          expect(make_tab[1]).to(
            include("Mertz drafted a-plan.yml, and nobody had changed it, so the song was arranged anew.")
          )
          expect(tab).to eq(found)
        end
      end

      it "gives the plan of a part a name of its own" do
        with_option(piano(measures: 4), "--measures", "2-3") do |part, _|
          expect(Dir["*plan.yml"]).to eq(["a-measures-2-3-plan.yml"])
          expect(make_tab[1]).not_to include("Followed")
          make_tab("--measures", "2-3")
          expect(tab).to eq(part)
        end
      end

      it "says how it plays the repeats of a score, and takes its measures by their numbers on the page" do
        in_folder do |folder|
          Dir.chdir(folder) do
            File.write("a.musicxml", signed([], ["[1", ":|"], ["[2"], []))
            expect(run("a.musicxml", "-o", "a.txt")[1]).to include("measures 1-2, 1, 3-4 of the score")
            expect(run("a.musicxml", "-o", "a.txt", "--levels")[1]).to include("Wrote out the repeats")
            expect(run("a.musicxml", "-o", "a.txt", "--measures", "3-4")[1]).to include("Plays measures 3-4")
          end
        end
      end

      it "goes by the plan that it is told to" do
        with_option(piano) do |_, _|
          File.write("other.yml", File.read("a-plan.yml").sub(/^title: .*/, "title: Another"))
          expect(make_tab("--plan", "other.yml")[1]).to include("Followed other.yml.")
          expect(tab).to start_with("Another")
          expect(make_tab("--plan", "missing.yml").last).to include("missing.yml: no such file")
        end
      end

      it "leaves the plan alone when it listens section by section" do
        with_option(piano) do |_, _|
          status, printed, = make_tab("--sections")
          expect(status).to eq(0)
          expect(printed).not_to include("Followed")
        end
      end

      it "turns down a capo, with a plan and without" do
        with_option(piano) do |_, _|
          2.times do
            expect(make_tab("--capo", "2")).to match([1, "", /--capo only goes with music that is played as it is/])
            File.delete("a-plan.yml") if File.exist?("a-plan.yml")
          end
        end
      end

      it "turns down a highlight without anything to be an exception to" do
        with_option(piano) do |_, _|
          full = make_tab("--highlight", "1", "--difficulty", "full")
          expect(full.last).to include("--highlight does nothing in a full version. Add --difficulty")
          expect(make_tab("--difficulty", "1", "--highlight", "9").last).to include("There are no measures 9")
        end
      end
    end

    # Chords that the hand has to jump between, eight times in a measure.
    describe "with more in it than hands can play" do
      let(:busy) {
        chords = [[41, 53, 57, 60, 65, 69], [46, 58, 62, 65, 70, 74], [40, 55, 60, 64, 67, 72]]
        notes = Array.new(64) { |at| chords[at % 3].map { |pitch| [at * 24, at * 24 + 24, pitch] } }
        midi_file(notes.flat_map { |chord| chord.last(3) }, notes.flat_map { |chord| chord.first(3) })
      }

      it "says how much it left out, and how to get it back" do
        with_option(busy, "--transpose", "0") do |playable, said|
          expect(said).to match(/Left out \d+ notes so that hands can play it\. .* add --difficulty full\./)
          make_tab
          expect(tab).to eq(playable)
          expect(make_tab("--difficulty", "full")[1]).not_to include("Left out", "--difficulty full")
          expect(tab).not_to eq(playable)
        end
      end

      it "makes the full version of a plan that sets no limit, and says so" do
        with_option(busy, "--transpose", "0", "--difficulty", "full") do |full, _|
          expect(make_tab[1]).to include("a-plan.yml has no difficulty, so this is the full version.")
          expect(tab).to eq(full)
          expect(make_tab("--difficulty", "playable")[1]).to include("so that hands can play it")
        end
      end
    end

    it "puts a capo on guitar music" do
      with_option(guitar, "--capo", "2") { |made, _| expect(made).to include("Capo: 2", "<capo>2</capo>") }
    end

    it "plucks long notes again with --tremolo, in the pattern that was asked for" do
      long = midi_of([[0, 192, 45], [0, 192, 72], [192, 384, 45], [192, 384, 71]])
      with_option(long, "--tremolo", "pima") do |made, _|
        expect(made.scan("<note>").size).to be > 16
        make_tab("--tremolo", "pami")
        expect(tab).not_to eq(made)
      end
    end

    it "turns slow, high notes into harmonics with --harmonics" do
      with_option(midi_of([[0, 192, 45], [0, 192, 76]]), "--harmonics") { |made, _| expect(made).to match(/<\d+>-/) }
    end

    it "opens a recording as it is told to" do
      allow(Source).to receive(:open).and_raise(Error, "enough")
      make("a.mp3", "", "--beside", "b.mp3") { }
      expect(Source).to have_received(:open).with("a.mp3", hash_including(beside: "b.mp3", sections: true))
      make("a.mp3", "", "--piano") { }
      expect(Source).to have_received(:open).with("a.mp3", hash_including(piano: true, install: true))
      make("a.mp3", "", "--no-piano") { }
      expect(Source).to have_received(:open).with("a.mp3", hash_including(piano: false, sections: false))
      make("a.mp3", "") { }
      expect(Source).to have_received(:open).with("a.mp3", hash_including(piano: nil, sections: false))
      make("a.mp3", "", "--meter", "3/4", "--bpm", "70") { }
      expect(Source).to have_received(:open).with("a.mp3", hash_including(meter: [3, 4], bpm: 70.0))
    end

    {%w[--meter 3/4] => "a MIDI file", %w[--beside b.mp3] => "a MIDI file"}.each do |options, what|
      it "turns down #{options.first} for #{what}" do
        make("a.mid", guitar, *options) do |status, said|
          expect([status, said]).to eq([1, "#{options.first} is for recordings, and a.mid is #{what}\n"])
        end
      end
    end

    it "turns down --piano for a score" do
      expect(run(fixture("minuet.musicxml"), "--piano").last).to include("--piano is for recordings", "is a score")
    end

    describe "--odd" do
      it "says that it can't judge music without a tune" do
        with_option(guitar, "--odd") do |_, said|
          expect(said).to include("Musicality: can't say, because no tune is marked in it.")
          expect(said).not_to include("of 100. By question")
        end
      end

      it "counts one place as one" do
        allow(Judging::Oddities).to receive(:in).and_return(["measure 1: a hop"])
        with_option(guitar, "--odd") { |_, said| expect(said).to include("1 place sounds odd.") }
      end

      it "is in the JSON too, and so are insights" do
        make("a.mid", piano, "--odd", "--insights", "--json", "-o", "a.txt") do |_, printed|
          said = JSON.parse(printed)
          expect(said["odd"].join).to include("Musicality")
          expect(said["insights"]).to include("To play it well:")
        end
      end
    end

    describe "what a file doesn't say" do
      # One of Sor's studies, which begins with an upbeat, as in all of its files.
      let(:study) { File.binread(File.expand_path("../../../corpus/sor-op35-no14.mid", __dir__)) }

      it "counts a pickup that it finds, unless it is told of another" do
        with_option(study) do |tab, said|
          expect(tab).to match(/<measure [^>]*number="0"/)
          expect(said).to include("Counted a pickup of 1 quarter note", "add --pickup 0")
          expect(make_tab("--pickup", "0")[1]).not_to include("pickup")
          expect(File.read("a.musicxml")).not_to match(/<measure [^>]*number="0"/)
          expect(run("check", "a.mid")[1]).to include("Counted a pickup of 1 quarter note")
        end
      end

      it "counts measures from the pickup that it is told of" do
        with_option(study, "--measures", "1-2") do |found, _|
          make_tab("--measures", "1-2", "--pickup", "1")
          expect(tab).to eq(found)
          make_tab("--measures", "1-2", "--pickup", "0")
          expect(tab).not_to eq(found)
        end
      end

      it "takes what is written high for guitar music, unless it is told to leave it there" do
        with_option(midi_of([[0, 48, 57], [0, 48, 72], [48, 96, 76]])) do |low, said|
          expect(said).to include("sounds an octave lower than it is written")
          expect(make_tab("--transpose", "0")[1]).not_to include("octave lower")
          expect(tab).not_to eq(low)
        end
      end

      it "moves a part for a lower instrument to where it fits, unless it is told to leave it" do
        cello = [36, 43, 48, 50, 38, 43, 47, 48, 36].each_with_index.map { |pitch, index|
          [index * 48, index * 48 + 48, pitch]
        }
        with_option(midi_of(cello)) do |up, said|
          expect(said).to include("Moved it up 12 semitones", "add --transpose 0")
          expect(make_tab("--transpose", "0")[1]).not_to include("Moved it")
          expect(tab).not_to eq(up)
        end
      end

      it "reads a score with the name of a guitar as guitar notation" do
        name = "<part-list><score-part id='P1'><part-name>Guitar</part-name></score-part></part-list><part "
        text = score("D3:4", clef: true).document.to_s.sub("<part ", name)
        in_folder do |folder|
          Dir.chdir(folder) do
            File.write("a.musicxml", text)
            expect(run("a.musicxml", "-o", "a.txt")[1]).to include("sounds an octave lower than it is written")
            expect(run("chords", "a.musicxml").last).to include("If it isn't, add --no-guitar.")
            expect(run("chords", "a.musicxml", "--no-guitar").last).to eq("")
            expect(run("chords", "a.musicxml", "--guitar").last).to eq("")
          end
        end
      end
    end

    it "keeps a song that one of its parts would replace" do
      in_folder do |folder|
        Dir.chdir(folder) do
          File.binwrite("a-1.mid", piano)
          expect(run("a-1.mid", "--duet", "-o", "a.mid")).to match([1, "", /a-1\.mid is what this is made from/])
          expect(File.binread("a-1.mid")).to eq(piano)
        end
      end
    end

    it "reads a song from standard input and prints its tab, with the rest beside it" do
      before, $stdin = $stdin, StringIO.new(piano)
      in_folder do |folder|
        Dir.chdir(folder) do
          status, printed, said = run("-", "-o", "-")
          expect([status, said]).to eq([0, "Arranged for guitar.\n#{said.lines.drop(1).join}"])
          expect(printed).to start_with("song\nTuning:")
          expect(Dir["*"]).to be_empty
        end
      end

    ensure
      $stdin = before
    end

    it "asks for patience in one line, and only where somebody watches" do
      make("a.mid", guitar) { |_, said| expect(said).not_to include("Making a tab") }
      allow_any_instance_of(StringIO).to receive(:tty?).and_return(true)
      make("a.mid", guitar) { |_, said| expect(said).to include("Making a tab of a.mid.") }
      allow(Source).to receive(:open).and_raise(Error, "enough")
      make("a.mp3", "", "--piano") { |_, said|
        expect(said).to(
          eq(
            <<~TEXT
              Listening to a.mp3. That takes about as long as the music.
              enough
            TEXT
          )
        )
      }
    end
  end
end
