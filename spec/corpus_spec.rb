# typed: false
# frozen_string_literal: true

require "digest"

require_relative "../corpus/measurement"

RSpec.describe Corpus do
  it "comes near the grades that ABRSM gives" do
    folder = File.expand_path("../corpus/graded", __dir__)
    misses = YAML.load_file(File.join(folder, "pieces.yml")).map { |name, piece|
      tab = Mertz.tab(File.join(folder, "#{name}.mid"))
      (Mertz::Grading::Abrsm.estimate(tab) - piece["grade"]).abs
    }
    expect(misses.sum / misses.size).to(be < 1.3)
    expect(misses.max).to(be < 3)
  end

  guitar = Corpus::PIECES.select { |piece| piece.kind == "guitar" }

  def piece(name) = Corpus::PIECES.find { |found| found.name == name }
  def path(name) = File.join(Corpus::FOLDER, "#{name}.mid")
  def quantised(midi)
    Mertz::Songs::Midi.quantise(Mertz::Songs::Midi.read(midi).notes).first
  end

  def moments(notes) = notes.map { |start, _, pitch| [start, pitch] }

  it "lists every file" do
    found = Dir[File.join(Corpus::FOLDER, "*.mid")].map { |file| File.basename(file) }
    expect(Corpus::PIECES.map(&:file)).to(match_array(found))
  end

  Corpus::PIECES.each do |piece|
    describe piece.name do
      it "is unchanged and in the public domain" do
        expect(piece.license).to(eq("Public Domain"))
        expect(Digest::SHA256.hexdigest(piece.midi)).to(eq(piece.sha256))
        next unless piece.score

        printed = File.join(Corpus::FOLDER, "scores", "#{piece.name}.pdf")
        expect(Digest::SHA256.file(printed).hexdigest).to(eq(piece.score_sha256))
      end

      it "survives a MIDI round trip" do
        song = Mertz::Songs::Midi.read(piece.midi)
        notes = quantised(piece.midi)
        again = quantised(Mertz::Songs::Midi.write(notes, like: song))
        expect(moments(again).sort).to(eq(moments(notes).sort))
      end
    end
  end

  guitar.each do |piece|
    it "keeps every note of #{piece.name}" do
      made = piece.tab
      found = read_back(made).notes.map { |note| [(note.onset * 48).to_i, note.midi] }
      wanted = moments(quantised(piece.midi)).map do |start, pitch|
        [start, pitch + piece.transpose]
      end

      names = -> (list) { list.map { |start, pitch| [start, pitch % 12] }.sort }
      expect(names[found]).to(eq(names[wanted]))
      # The solver may move a note by an octave to avoid a jump, and has to say so.
      expect((wanted - found).size).to(eq(made.result.octaved.values.sum))
      expect(made.steps.flat_map { |step| step.shape.frets }.max).to(be <= 19)
    end
  end

  # Measures counted on the engraved scores, with a pickup as measure 0.
  {
    "chopin-prelude-op28-no4" => 0..25,
    "tchaikovsky-old-french-song" => 0..32,
    "satie-gymnopedie-1" => 1..47,
    "schumann-foreign-lands-op15-no1" => 1..22,
    "scriabin-etude-op2-no1" => 1..45
  }.each do |name, numbers|
    it "has the measures of the printed score of #{name}" do
      printed = printed_measures(piece(name).tab).map(&:first)
      expect(printed).to(eq(numbers.to_a))
    end
  end

  describe Corpus::Measurement do
    def baseline(name) = described_class.baseline.find { |row| row.name == name }

    Corpus::PIECES.each do |piece|
      it "is no worse than before on #{piece.name}" do
        row = described_class.of_tab(piece)
        expect(row.worse_than(baseline(row.name))).to(
          be_empty,
          "If this is intended, run rake corpus:accept"
        )
        expect([row.left_out, row.impossible]).to(eq([0, 0])) if piece.kind == "guitar"
      end
    end

    Corpus::SOLOS.each_key do |name|
      it "is no worse than before on #{name} as a solo" do
        row = described_class.of_solo(piece(name))
        expect(row.worse_than(baseline(row.name))).to(
          be_empty,
          "If this is intended, run rake corpus:accept"
        )
      end
    end

    # What the plain command writes, and its levels. The baseline has no say in the last two.
    Corpus::PIECES.each do |piece|
      it "is playable to the end as mertz makes #{piece.name}" do
        described_class.of_made(piece).each do |row|
          expect(row.worse_than(baseline(row.name))).to(
            be_empty,
            "#{row.name} got worse. If this is intended, run rake corpus:accept"
          )
          expect(row).to(have_attributes(impossible: 0, end_kept: true), row.name)
        end
      end
    end

    it "notices a worse result" do
      good = baseline("greensleaves")
      bad = described_class.new(
        **good.serialize.transform_keys(&:to_sym),
        left_out: 1,
        top_kept: 90,
        key_found: false
      )
      expect(bad.worse_than(good)).to(
        eq(["top_kept 100 -> 90", "left_out 0 -> 1", "key_found true -> false"])
      )
      expect(good.worse_than(bad)).to(be_empty)
    end
  end

  describe "the piano pieces as solos" do
    %w[
      chopin-prelude-op28-no4
      satie-gymnopedie-1
      schumann-foreign-lands-op15-no1
      scriabin-etude-op2-no1
      tchaikovsky-old-french-song
    ]
      .each do |name|
        it "makes #{name} playable from a plan that nobody has edited" do
          song = Mertz::Songs::Midi.read(piece(name).midi)
          draft = Mertz::Arranging::Piano::PlanDraft.new(song, title: name).to_s
          plan = Mertz::Arranging::Piano::Plan.parse(draft)
          tab = Mertz::Arranging::Piano::Arranger.new(song, plan:, title: name).call
          expect(tab.level).to(be <= 4)
          expect(tab.result.dropped).to(be_empty)
          Dir.mktmpdir do |folder|
            path = File.join(folder, "solo.musicxml")
            File.write(path, tab.musicxml)
            expect(Mertz::Judging::Audit.new(path).impossible).to(be_empty)
          end
        end
      end
  end

  describe "the exported recordings" do
    # The notes a tab plays, as [seconds, pitch].
    def played(tab)
      tab.steps.flat_map do |step|
        step.shape.pitches.map { |pitch| [tab.clock.seconds_at(step.tick), pitch] }
      end
    end

    %w[greensleaves horetzky-last-rose-of-summer].each do |name|
      it "hears nine notes in ten of #{name}, with one in ten to spare" do
        unless File.file?(Mertz::Listening::Recognizer::MODEL) && Mertz::Common::Programs.find("ffmpeg")
          skip("the basic-pitch model or ffmpeg isn't here")
        end

        recording = File.join(Corpus::EXPORTS, "#{name}.mp3")
        skip("run rake corpus:export first") unless File.file?(recording)

        heard = Mertz::Listening::Transcription.of(recording).notes
        close = lambda do |(time, pitch), note|
          note.pitch == pitch && (note.start - time).abs <= 0.05
        end

        wanted = played(piece(name).tab)
        found = wanted.count { |strike| heard.any? { |note| close[strike, note] } }
        right = heard.count { |note| wanted.any? { |strike| close[strike, note] } }
        expect(found.fdiv(wanted.size)).to(be >= 0.9)
        expect(right.fdiv(heard.size)).to(be >= 0.9)
      end
    end
  end

  it "brings music down that is stored at written pitch, and only that" do
    shifts = %w[greensleaves horetzky-last-rose-of-summer sanz-preludio sor-op35-no14].map { |name|
      Mertz.tab(path(name)).result.transpose
    }
    expect(shifts).to(eq([-12, -12, -12, 0]))
  end

  it "drafts a plan with the dynamics of the score" do
    song = Mertz::Songs::Midi.read(piece("schumann-ich-grolle-nicht").midi)
    draft = Mertz::Arranging::Piano::PlanDraft.new(song, title: "x").to_s
    expect(Mertz::Arranging::Piano::Plan.parse(draft).cues).not_to(be_empty)
  end

  # Six of the seven that weren't written for guitar don't fit it. The Tchaikovsky does.
  it "arranges what wasn't written for guitar, and leaves the rest alone" do
    arranged = Corpus::PIECES.map(&:name).select { |name|
      maker = piece(name).maker
      maker.tab
      maker.draft || maker.found_tune?
    }
    expect(arranged).to(
      contain_exactly(
        "chopin-prelude-op28-no4",
        "satie-gymnopedie-1",
        "schubert-heidenroeslein",
        "schumann-foreign-lands-op15-no1",
        "schumann-ich-grolle-nicht",
        "scriabin-etude-op2-no1"
      )
    )
  end
end
