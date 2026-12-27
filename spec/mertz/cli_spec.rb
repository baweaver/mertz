# typed: false
# frozen_string_literal: true

require "stringio"

RSpec.describe Mertz::CLI do
  let(:minuet) { fixture("minuet.musicxml") }

  # -> [exit status, what it printed, what it complained about]
  def run(*words)
    out, err, $stdout, $stderr = $stdout, $stderr, StringIO.new, StringIO.new
    status = described_class.run(words)
    [status, $stdout.string, $stderr.string]
  ensure
    $stdout, $stderr = out, err
  end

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

  # Runs mertz in a folder of its own, with a file in it.
  def make(name, contents, *options)
    in_folder do |folder|
      Dir.chdir(folder) do
        File.binwrite(name, contents)
        status, printed, problem = run(name, *options)
        yield(status, printed + problem)
      end
    end
  end

  let(:guitar) { midi_of([[0, 48, 45], [0, 48, 60], [48, 96, 64]]) }

  # Too low and too wide for a guitar.
  let(:piano) do
    right = Array.new(8) { |index| [index * 48, (index + 1) * 48, 76 + index % 3] }
    chords = Array.new(8) { |index|
      [52, 55, 60, 64, 67, 72].map { |pitch| [index * 48, index * 48 + 48, pitch] }
    }
    midi_file(right, chords.flatten(1), Array.new(4) { |bar| [bar * 96, bar * 96 + 96, 28] })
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
      expect(run("audit", "b.musicxml")[1]).to(include("0 impossible"))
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

  it "says what it heard in a recording, and what to try" do
    # Only the hearing is left out.
    frames = Mertz::Listening.frames_of([[45, 0.5, 1.4], [60, 1.0, 1.9], [64, 1.5, 2.4]])
    allow(Mertz::Listening::Setup).to(receive(:new).and_return(double(prepare: nil)))
    allow(Mertz::Listening::Transcription).to(receive(:of)) { |_, bpm:|
      Mertz::Listening::Transcription.new(frames, title: "a/tune: live", bpm: bpm || 120.0)
    }
    make("a.mp3", "") do |_, printed|
      expect(printed).to(include("Wrote a tune live-guitar.pdf", "try --bpm 60, 240, 80"))
      expect(run("a.mp3", "--bpm", "120", "--meter", "3/4")[1]).not_to(include("try --bpm"))
    end
  end

  it "shows one way to use it, and the rest when asked" do
    expect(run[1]).to(include("mertz SONG"))
    expect(run[1].lines.size).to(be < 12)
    expect(run("help")[1]).to(include("mertz SONG", "mertz voicings", "--capo"))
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
    song = File.expand_path("../../corpus/schumann-ich-grolle-nicht.mid", __dir__)
    in_folder do |folder|
      Dir.chdir(folder) do
        status, printed = run(song, "--difficulty", "4", "-o", "easy.txt")
        expect(status).to(eq(0))
        expect(printed).to(include("to make it easier", "As written it would be"))
        expect(File.read("schumann-ich-grolle-nicht-plan.yml")).to(include("difficulty: 4"))
        expect(run(song, "--highlight", "3-4", "--highlight", "9", "-o", "easy.txt")[1]).to(
          include("the high point: measures 3-4, 9.")
        )
      end
    end
  end

  it "says which version it is" do
    asked = -> { Mertz::CLI.run(%w[--version]) }
    printed = output("mertz #{Mertz::VERSION}\n").to_stdout
    expect { expect(&asked).to(raise_error(SystemExit)) }.to(printed)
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
    it "compares tabs in numbers and in a picture" do
      make("a.mid", guitar, "-o", "a.json") do |status, _|
        expect(status).to(eq(0))
        status, printed, = run("compare", "a.json", "a.json", "-o", "both.svg")
        expect([status, printed.scan(/hands \d/).size]).to(eq([0, 2]))
        expect(File.read("both.svg")).to(start_with("<svg"))
        expect(run("compare", "missing.json").last).to(include("no such file"))
      end
    end

    it "explains what is wrong with #{words.join(" ").inspect}" do
      status, _, problem = run(*words)
      expect(status).to(eq(1))
      expect(problem).not_to(be_empty)
    end
  end
end
