# typed: false
# frozen_string_literal: true

RSpec.describe Mertz::CLI do
  include(CLIHelpers)

  let(:minuet) { fixture("minuet.musicxml") }

  it "spells a scale" do
    status, printed, = run("scale", "A", "harmonic_minor")
    expect(status).to(eq(0))
    expect(printed).to(include("A B C D E F G#"))
  end

  {
    "chords" => [:minuet],
    "keys" => [:minuet],
    "parallels" => [:minuet],
    "voicings" => ["D7/F#"],
    "blend" => %w[C Dm],
    "harmonize" => ["C D E F"],
    "thin" => ["G2 D3 F3 G3 B3 D4 G4"],
    "bass" => [:minuet],
    "fill" => [:minuet]
  }.each do |command, words|
    it "answers #{command} in words and in JSON" do
      words = words.map { |word| word == :minuet ? minuet : word }
      status, printed, problem = run(command, *words)
      expect([status, problem]).to(eq([0, ""]))
      expect(printed).not_to(be_empty)
      expect(JSON.parse(run(command, *words, "--json")[1])).to(be_truthy)
    end
  end

  it "writes a PDF next to you when it is given a song" do
    make("Some_Song.mid", guitar) do |status, printed|
      expect([status, printed]).to(match([0, /Wrote Some_Song-guitar\.pdf\. Difficulty \d/]))
      expect(Dir["*"]).to(contain_exactly("Some_Song.mid", "Some_Song-guitar.pdf"))
    end
  end

  it "writes the files it is asked for, which audit can read" do
    make("a.mid", guitar, "-o", "b.txt", "-o", "b.musicxml") do
      expect(File.read("b.txt")).to(include("Tuning: E A D G B E"))
      expect(run("audit", "b.musicxml")[1]).to(include("0 hurried moves, 0 impossible"))
    end
  end

  it "arranges what a guitar can't play, and follows the plan the next time" do
    make("a.mid", piano) do |_, printed|
      expect(printed).to(include("To change how, edit a-plan.yml"))
      plan = File.read("a-plan.yml")
      File.write("a-plan.yml", plan.sub(/^title: .*/, "title: By hand"))
      expect(run("a.mid", "-o", "a.txt")[1]).to(include("Followed a-plan.yml"))
      expect(File.read("a.txt")).to(start_with("By hand"))
      expect(File.read("a-plan.yml")).to(include("title: By hand"))
    end
  end

  it "says so if it looked for the tune, and writes no plan" do
    tune = [79, 76, 77, 74, 75, 77].cycle.first(24).each_with_index.map { |pitch, at| [at * 24, at * 24 + 24, pitch] }
    broken = [58, 63, 67, 70].cycle.first(48).each_with_index.map { |pitch, at| [at * 12, at * 12 + 12, pitch] }
    low = Array.new(6) { |half| [half * 96, half * 96 + 96, 27] }
    make("a.mid", midi_file(tune, broken + low), "-o", "a.txt") do |status, printed|
      expect([status, File.exist?("a-plan.yml")]).to(eq([0, false]))
      expect(printed).to(include("around the tune that it found", "As written it would be"))
      expect(File.read("a.txt")).to(match(/Kept from the original: \d+ of \d+ notes/))
    end
  end

  it "says so if it arranged around a singer, and does what it is told instead" do
    voice = "\xFF\x03\x05Voice".b
    piano = "\xFF\x03\x05Piano".b
    sung = [67, 69, 71, 72].each_with_index.map { |pitch, at| [at * 48, at * 48 + 48, pitch] }
    over = [76, 79, 77, 81].cycle.first(8).each_with_index.map { |pitch, at| [at * 24, at * 24 + 24, pitch] }
    names = [voice, piano, piano]
    file = midi_file(
      sung,
      over + over.map { |start, stop, pitch| [start, stop, pitch - 9] },
      [[0, 96, 28], [96, 192, 35]]
    )
    named = file.split("MTrk".b).each_with_index.map { |track, index|
      name = names[index - 2] if index > 1
      name ? [track.unpack1("N") + name.bytesize + 1].pack("N") + "\0".b + name + track.byteslice(4..) : track
    }
    make("a.mid", named.join("MTrk".b), "-o", "a.txt") do |status, printed|
      expect([status, File.exist?("a-plan.yml")]).to(eq([0, false]))
      expect(printed).to(include("Arranged for guitar, around Voice.", "try --tune found", "As written it would be"))
      expect(run("a.mid", "-o", "b.txt", "--tune", "top")[1]).not_to(include("around Voice"))
    end
  end

  it "says what it heard in a recording, and what to try" do
    # Only the hearing is left out.
    frames = Mertz::Listening.frames_of([[45, 0.5, 1.4], [60, 1.0, 1.9], [64, 1.5, 2.4]])
    allow(Mertz::Listening::Setup).to(receive(:new).and_return(double(prepare: nil)))
    ear = double
    allow(Mertz::Listening::Piano::Files).to(receive(:new).and_return(double(here?: false)))
    allow(Mertz::Listening::Listener).to(receive(:new).and_return(ear))
    allow(ear).to(receive(:call)) { |_, bpm:|
      Mertz::Listening::Transcription.new(frames, title: "a/tune: live", bpm: bpm || 120.0)
    }
    make("a.mp3", "") do |_, printed|
      expect(printed).to(include("Wrote a tune live-guitar.pdf", "try --bpm 60, 240, 80"))
      expect(printed.scan("mertz setup").size).to(eq(1))
      expect(run("a.mp3", "--no-piano")[1]).not_to(include("mertz setup"))
      expect(run("a.mp3", "--bpm", "120", "--meter", "3/4")[1]).not_to(include("try --bpm"))
    end
  end

  it "says so if a recording had to be arranged, and only then" do
    allow(Mertz::Listening::Setup).to(receive(:new).and_return(double(prepare: nil)))
    allow(Mertz::Listening::Piano::Files).to(receive(:new).and_return(double(here?: false)))
    hear = -> (chord) {
      notes = Array.new(24) { |at| [chord[at % 4], at / 4 * 1.0, at / 4 * 1.0 + 0.9] }
      heard = Mertz::Listening::Transcription.new(Mertz::Listening.frames_of(notes, length: 7.0), title: "a")
      allow(Mertz::Listening::Listener).to(receive(:new).and_return(double(call: heard)))
    }
    hear.call([45, 52, 57, 60])
    make("a.mp3", "", "-o", "a.txt") { |_, printed| expect(printed).not_to(include("around the tune")) }
    hear.call([40, 41, 42, 86])
    make("a.mp3", "", "-o", "a.txt") { |_, printed| expect(printed).to(include("around the tune that it found")) }
  end

  it "shows one way to use it, and the rest when asked" do
    expect(run[1]).to(include("mertz SONG"))
    expect(run[1].lines.size).to(be < 12)
    expect(run("help")[1]).to(include("mertz SONG", "--difficulty", "mertz help options", "mertz help tools"))
    expect(run("help")[1]).not_to(include("--tune"))
    expect(run("a.mid", "--help")).to(eq(run("help")))
    expect(run("help", "options")[1]).to(include("Overrule what Mertz finds:", "--tune", "--pickup", "--capo"))
    expect(run("help", "tools")[1]).to(include("mertz voicings", "--melody"))
    expect(run("chords", "-h")).to(eq(run("help", "tools")))
  end

  it "explains every option on one of the pages of its help" do
    pages = [[], ["options"], ["tools"]].map { |topic|
      run("help", *topic)[1].scan(/^ +(?:-o, )?--(?:\[no-\])?([a-z]+)/).flatten
    }
    all = Mertz::CLI::OptionReader
      .new(Mertz::CLI::Options.new)
      .parser
      .help
      .scan(/^ +(?:-o, )?--(?:\[no-\])?([a-z]+)/)
      .flatten
    expect(pages.flatten).to(match_array(all))
    expect(pages.first.size).to(be < 9)
  end

  it "checks a MIDI file for wrong notes" do
    in_folder do |folder|
      midi = File.join(folder, "a.mid")
      File.binwrite(midi, midi_of([[0, 48, 60], [0, 48, 61]]))
      expect(run("check", midi)).to(
        match([0, /C4 +clash +against C#4\n.*2 doubts about 2 notes/m, ""])
      )
    end
  end

  it "takes the options of every command" do
    blend = %w[blend C Dm --key C --tuning drop-d --stretch 1.1 --style classical --limit 1]
    voicing = %w[voicings C --melody C5 --bass C3 --voices 4]
    fill = ["fill", minuet, "--rhythm", "offbeats", "--voices", "1", "--guitar"]
    [blend, voicing, fill].each { |words| expect(run(*words).first).to(eq(0)) }
    expect(run("blend", "x32010", "xx0231", "--strategy", "suspension").first).to(eq(0))
  end

  {
    %w[--insights] => ["To play it well:"],
    %w[--insights --practice] => ["To play it well:"],
    %w[--insights --levels --tune top] => ["To play it well:"],
    %w[--insights --duet] => ["To play guitar 1 well:", "To play guitar 2 well:"]
  }.each do |options, headings|
    it "says what a piece takes with #{options.join(" ")}" do
      make("a.mid", piano, *options, "-o", "a.txt") do |status, printed|
        expect(status).to(eq(0))
        expect(printed.scan(/^To play .* well:$/)).to(eq(headings))
        expect(printed).to(include("--practice takes them apart."))
      end
    end
  end

  it "writes a file for each level" do
    make("a.mid", piano, "--levels", "--tune", "top", "-o", "a.txt") do |status, printed|
      expect([status, printed]).to(match([0, /Wrote a\.txt\. Difficulty \d.*ABRSM Grade \d/]))
      expect(Dir["a*.txt"].size).to(eq(printed.scan("Wrote").size))
    end
  end

  it "writes a part for each of two guitars, and one recording" do
    make("a.mid", piano, "--duet", "-o", "a.txt", "-o", "a.wav") do |status, printed|
      expect([status, printed]).to(match([0, /both guitars together/]))
      expect(Dir["a[-.]*"]).to(contain_exactly("a.mid", "a-1.txt", "a-2.txt", "a.wav"))
    end
  end

  it "says when no part is long enough" do
    make("a.mid", guitar, "--segments") do |status, printed|
      expect([status, printed]).to(match([1, /No eight measures/]))
    end
  end

  it "doesn't write a part over the tab of the whole song" do
    make("a.mid", guitar) do
      run("a.mid", "--measures", "1-1")
      expect(Dir["*.pdf"]).to(contain_exactly("a-guitar.pdf", "a-measures-1-guitar.pdf"))
    end
  end

  it "takes some of the measures, in a key and at a tempo" do
    chosen = %w[--measures 1-1 --key Am --bpm 72 -o a.txt -o a.mid.musicxml]
    make("a.mid", guitar, *chosen) do |status, _|
      expect(status).to(eq(0))
      expect(File.read("a.mid.musicxml")).to(include("tempo=\"72\""))
    end

    make("a.mid", guitar, "--measures", "7-9") do |status, printed|
      expect([status, printed]).to(match([1, /no measures 7-9/]))
    end
  end

  it "makes music easier on request, and says what that took" do
    make("a.mid", piano(measures: 8), "--difficulty", "1", "-o", "easy.txt") do |status, printed|
      expect(status).to(eq(0))
      expect(printed).to(include("to make it easier", "As written it would be"))
      expect(File.read("a-plan.yml")).to(include("difficulty: 1"))
      expect(run("a.mid", "--highlight", "3-4", "--highlight", "7", "-o", "easy.txt")[1]).to(
        include("the high point: measures 3-4, 7.", "a-plan.yml asks for difficulty 1.")
      )
    end
  end

  it "compares tabs in numbers and in a picture" do
    make("a.mid", guitar, "-o", "a.json") do |status, _|
      expect(status).to(eq(0))
      status, printed, = run("compare", "a.json", "a.json", "-o", "both.svg")
      expect([status, printed.scan(/hands \d/).size]).to(eq([0, 2]))
      expect(File.read("both.svg")).to(start_with("<svg"))
      expect(run("compare", "missing.json").last).to(include("no such file"))
    end
  end

  it "says how busy the left hand gets" do
    chords = [[46, 58, 62], [51, 63, 67]]
    song = midi_of(Array.new(64) { |at| chords[at % 2].map { |pitch| [at * 12, at * 12 + 12, pitch] } }.flatten(1))
    make("a.mid", song, "-o", "a.txt", "--json") do |_, printed|
      data = JSON.parse(printed)
      expect(data["busiest"]).to(include("measures", "grips", "moves", "over" => true))
      expect(data).to(include("difficulty", "abrsm", "hurried"))
      expect(run("a.mid", "-o", "a.txt")[1]).to(
        match(/The left hand needs a rest in measures 1-\d: \d\.\d+ new grips a second/)
      )
      expect(JSON.parse(run("a.mid", "-o", "a.txt", "--levels", "--json")[1])["tabs"]).to(
        all(include("busiest", "hurried"))
      )
    end
  end

  it "says which version it is" do
    asked = -> { Mertz::CLI.run(%w[--version]) }
    printed = output("mertz #{Mertz::VERSION}\n").to_stdout
    expect { expect(&asked).to(raise_error(SystemExit)) }.to(printed)
  end

  it "knows the short names of the two things that people type first" do
    asked = -> { Mertz::CLI.run(%w[-v]) }
    expect { expect(&asked).to(raise_error(SystemExit)) }.to(output(/\Amertz #{Mertz::VERSION}$/).to_stdout)
    expect(run("-h")).to(eq(run("help")))
  end

  it "says what is wrong even when Ruby is told to be quiet" do
    loud, $VERBOSE = $VERBOSE, nil
    expect(run("nope").last).not_to(be_empty)
  ensure
    $VERBOSE = loud
  end

  [
    ["nope"],
    ["voicings", "H7"],
    %w[scale C wrong],
    ["missing.mid"],
    ["audit", "missing.musicxml"],
    ["check", "missing.mid"],
    ["a.mp3", "--meter", "waltz"],
    ["missing.mid", "--difficulty", "40"],
    ["missing.mid", "--highlight", "loud"],
    %w[blend C],
    ["missing.mid", "-o", "a.docx"]
  ].each do |words|
    it "explains what is wrong with #{words.join(" ").inspect}" do
      status, _, problem = run(*words)
      expect(status).to(eq(1))
      expect(problem).not_to(be_empty)
    end
  end

  {
    ["cut.mid"] => /cut short/,
    ["closed.mid"] => /\Aclosed\.mid: Permission denied\n\z/,
    ["a.mid", "-o", "nowhere/a.pdf"] => /there is no folder nowhere/,
    ["a.mid", "-o", "closed.mid"] => /may not write there/,
    ["a.mid", "-o", "a.mid"] => /a\.mid is what this is made from/,
    ["a.mid", "-o", "folder.txt"] => /it is a folder/,
    %w[audit a.mid] => /is a MIDI file, and this needs MusicXML/,
    %w[keys a.mid] => /is a MIDI file, and this needs MusicXML/,
    %w[compare a.mid] => /isn't a tab/,
    %w[compare other.json] => /isn't a tab/,
    %w[compare other.json -o both.pdf] => /use one of \.svg/,
    %w[check a.mid --against a.mid] => /no text tab/,
    ["bass", :minuet, "-o", "bass.pdf"] => /use one of \.musicxml \.xml/,
    ["bass", :minuet, "-o", "a.xml", "-o", "b.xml"] => /one score/,
    ["bass", :minuet, "-o", :minuet] => /would be lost/,
    ["fill", :minuet, "--rhythm", "waltz"] => /--rhythm can be block/,
    ["chrods", :minuet] => /Did you mean mertz chords/,
    ["tab.gpx"] => /MIDI files.*MusicXML scores.*recordings/,
    ["a.mid", "--pages", "1-2"] => /--pages is for printed music/,
    ["a.mid", "--score", "b.pdf"] => /has to end in \.musicxml/,
    ["--odd"] => /Name a song too/
  }.each do |words, problem|
    it "says in a line why it can't do #{words.join(" ")}" do
      in_folder do |folder|
        Dir.chdir(folder) do
          %w[a.mid closed.mid].each { |name| File.binwrite(name, guitar) }
          File.chmod(0, "closed.mid")
          File.binwrite("cut.mid", guitar[0, guitar.size / 2])
          File.write("other.json", "{\"a\": 1}")
          File.write("tab.gpx", "%PDF")
          Dir.mkdir("folder.txt")
          FileUtils.cp(minuet, "minuet.musicxml")
          status, printed, said = run(*words.map { |word| word == :minuet ? "minuet.musicxml" : word })
          expect([status, printed, said.lines.size]).to(eq([1, "", 1]))
          expect(said).to(match(problem))
          expect(File.binread("a.mid")).to(eq(guitar))
        end
      end
    end
  end

  it "stops without a word when somebody stops it" do
    allow(Mertz::Source).to(receive(:open).and_raise(Interrupt))
    make("a.mid", guitar) { |status, printed| expect([status, printed]).to(eq([130, ""])) }
  end

  it "says what is wrong even when Ruby's warnings are off" do
    before, $VERBOSE = $VERBOSE, nil
    expect(run("nosuch.mid").last).to(include("nosuch.mid is not a file"))
  ensure
    $VERBOSE = before
  end

  it "counts one thing as one" do
    in_folder do |folder|
      midi = File.join(folder, "a.mid")
      File.binwrite(midi, midi_of([[0, 48, 60]]))
      expect(run("check", midi)[1]).to(include("0 doubts about 1 note."))
    end
  end
end
