# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe Maker do
    # Every file in the corpus, by what a player would call it.
    def made(name)
      folder = File.expand_path("../../corpus", __dir__)
      maker = Maker.new(Source.open(File.join(folder, "#{name}.mid")))
      [maker.tab, maker.draft]
    end

    it "plays guitar music as it is written, an octave down if it is stored high" do
      tab, draft = made("greensleaves")
      expect([draft, tab.result.transpose, tab.level]).to eq([nil, -OCTAVE, 2])
    end

    it "leaves guitar music alone that has a track for each voice" do
      tab, draft = made("tarrega-claro-de-luna")
      expect([draft, tab.kept, tab.result.dropped]).to eq([nil, nil, []])
    end

    it "arranges piano music, and says how" do
      tab, draft = made("chopin-prelude-op28-no4")
      expect(draft).to include("sections:")
      expect(tab.level).to be <= 3
    end

    it "arranges keyboard music that lies too high" do
      maker = Maker.new(Source.open(fixture("minuet.musicxml")))
      expect(maker.tab.level).to be <= 3
      expect(maker.draft).not_to be_nil
    end

    it "makes a tab in one line of Ruby" do
      expect(Mertz.tab(fixture("minuet.musicxml"))).to be_a(Tabs::Tab)
    end

    it "takes the options of a maker and a path in that line" do
      path = Pathname(fixture("minuet.musicxml"))
      tab = Mertz.tab(path, tuning: "drop-d", bpm: 71.0, difficulty: 1)
      expect([tab.result.tuning, tab.clock.tempos.map(&:last).uniq]).to eq(["drop-d", [71.0]])
      expect(tab.level).to be < Mertz.tab(path).level
      expect { Mertz.tab(path, colour: 1) }.to raise_error(ArgumentError, /colour/)
    end
  end

  RSpec.describe Maker, "with a singer" do
    # A singer under the top of a piano, and then the piano alone.
    let(:voice) {
      [67, 69, 71, 72, 71, 69, 67, 66].each_with_index.map { |pitch, at| [at * BEAT, at * BEAT + BEAT, pitch] }
    }
    let(:right) do
      over = [76, 79, 77, 81].cycle.first(24).each_with_index.map { |pitch, at| [at * 24, at * 24 + 24, pitch] }
      over + over.select { |start, _, _| (start % BEAT).zero? }.map { |start, stop, pitch| [start, stop, pitch - 9] }
    end

    let(:left) { Array.new(6) { |half| [half * 96, half * 96 + 96, half.even? ? 28 : 35] } }

    def source(names, tracks) = Source.new(
      title: "Song",
      song: blank_song.with(tracks:, players: names.map { |name| Songs::Player.new(name:) })
    )

    let(:song) { source(["Piano", "Voice", "Piano"], [right, voice, left]) }

    def text(source, **) = Maker.new(source, **).tab.text

    # What a tab has where the singer sings, without the octave.
    def sung(tab)
      voice.map { |start, _, _| (tab.markings.lead.fetch(start) - tab.result.transpose) % OCTAVE }
    end

    it "arranges around the singer without being asked, wherever the part is" do
      maker = Maker.new(song)
      expect(sung(maker.tab)).to eq(voice.map { |_, _, pitch| pitch % OCTAVE })
      expect([maker.solo_part, maker.found_tune?, maker.draft, maker.natural.nil?]).to eq(["Voice", true, nil, false])
      expect(maker.tab.text).to eq(text(source(%w[Voice Piano Piano], [voice, right, left]), tune: :voice))
    end

    it "plays the piano's tune where nobody sings" do
      tab = Maker.new(song).tab
      expect(tab.markings.lead.keys.max).to be >= 2 * BAR + 3 * BEAT
    end

    it "does the same with a pickup, a tempo and a key of its own" do
      options = {pickup: 1.0, bpm: 90.0, transpose: 2}
      maker = Maker.new(song, **options)
      expect([maker.tab.result.transpose, maker.solo_part]).to eq([2, "Voice"])
    end

    it "gives the singer's part to the first of two guitars, and to a tremolo" do
      first, = Maker.new(song).duet
      told, = Maker.new(source(%w[Voice Piano Piano], [voice, right, left]), tune: :voice).duet
      expect(first.text).to eq(told.text)
      maker = Maker.new(song, tremolo: "pami", bpm: 60.0)
      expect([maker.tab.markings.tremolo, maker.solo_part]).to eq(%w[pami Voice])
    end

    it "keeps to what it is told: another tune, or a plan" do
      expect(Maker.new(song, tune: :top).tap(&:tab).solo_part).to be_nil
      plan = Arranging::Piano::Plan.parse(Arranging::Piano::PlanDraft.new(song.song, title: "x").to_s)
      maker = Maker.new(song, plan:)
      expect([maker.tab.kept.nil?, maker.follows_plan?, maker.solo_part]).to eq([false, true, nil])
    end

    it "arranges the same notes as before where nobody is a soloist" do
      hands = %w[Piano Piano Piano]
      tracks = [voice, right, left]
      expect(text(source(hands, tracks))).to eq(text(source([], tracks)))
    end

    it "leaves alone what a guitar can play as it is written" do
      low = voice.map { |start, stop, pitch| [start, stop, pitch - 7] }
      maker = Maker.new(source(%w[Voice Guitar], [low, [[0, BAR, 45], [BAR, 2 * BAR, 40]]]))
      expect([maker.tab.kept, maker.solo_part]).to eq([nil, nil])
    end
  end

  RSpec.describe Maker, "with piano music" do
    include CLIHelpers

    let(:source) { Source.new(title: "Study", song: Songs::Midi.read(piano(measures: 8))) }
    let(:plan) {
      Arranging::Piano::Plan.parse(
        <<~TEXT
          transpose: 2
          right: [1]
          left: [2, 3]
          sections:
            - {from: 1.1, texture: chords, octave: -1, bpm: 60, bpm_at_end: 90}
            - {from: 3.1, texture: chords, octave: -1, bpm: 120}
        TEXT
      )
    }

    def transpose_of(tab) = tab.result.transpose

    it "makes its tab once" do
      maker = Maker.new(source)
      expect(maker.tab).to equal(maker.tab)
    end

    it "says how far the music was moved, however the tab is made" do
      expect(transpose_of(Maker.new(source, plan:).tab)).to eq(2)
      expect(transpose_of(Maker.new(source, plan:, difficulty: 1).tab)).to eq(2)
      expect(Maker.new(source, plan:).levels.values.map { |tab| transpose_of(tab) }.uniq).to eq([2])
      expect(transpose_of(Maker.new(source, tune: :top, transpose: 3).tab)).to eq(3)
      expect(Maker.new(source, transpose: 3).duet.map { |tab| transpose_of(tab) }).to eq([3, 3])
      expect(transpose_of(Maker.new(source, plan:).tab.excerpt(2..3))).to eq(2)
    end

    it "plays a plan at one tempo if there is one" do
      expect(Maker.new(source, plan:).tab.clock.tempos.size).to be > 2
      expect(Maker.new(source, plan:, bpm: 70.0).tab.clock.tempos).to eq([[0.0, 70.0]])
    end

    it "keeps the sections of a plan where they are when the pickup changes" do
      moved = Maker.new(source, plan:, pickup: 1.0).tab
      starts = [plan, plan.with_pickup(1.0, song: source.song)].map { |one| one.sections.map(&:from) }
      expect(starts).to eq([%w[1.1 3.1], %w[0.1 2.4]])
      expect(moved.measures.first.number).to eq(0)
      expect(moved.clock.tempos.last).to eq(Maker.new(source, plan:).tab.clock.tempos.last)
    end

    it "turns down a pickup that is longer than a measure" do
      expect { Maker.new(source, pickup: 99.0) }.to raise_error(Error, /from 0 to 4 quarter notes/)
    end

    it "has no capo for what it arranges, and no trouble without one" do
      [{plan:}, {tune: :top}, {}].each do |how|
        expect { Maker.new(source, capo: 2, **how).tab }.to raise_error(Error, /--capo only goes with music/)
      end

      expect { Maker.new(source, capo: 2).duet }.to raise_error(Error, /--capo only goes with music/)
    end
  end

  RSpec.describe Maker, "with music that asks too much of the hands" do
    # Sixteenths in broken tenths under a tune in chords.
    let(:source) {
      low = [45, 41, 38, 40]
      left = Array.new(64) { |at| [at * 12, at * 12 + 12, low[at / 16 % 4] + [0, 7, 16, 12][at % 4]] }
      tune = [76, 81, 79, 77, 74, 76, 72, 71]
      right = Array.new(32) { |at| [0, 4, 9].map { |under| [at * 24, at * 24 + 24, tune[at % 8] - under] } }
      tracks = [right.flatten(1), left]
      song = Songs::Midi::Song.new(tracks:, tempos: [[0.0, 120.0]], meters: [[0, 4, 4]], keys: [[0.0, 0]])
      Source.new(title: "Study", song:)
    }

    def late(tab) = Guitar::Haste.in(tab.steps, clock: tab.clock).size

    it "writes what hands can play, and everything when asked" do
      maker, full = Maker.new(source), Maker.new(source, difficulty: :full)
      expect(maker.tab.spans).to eq(maker.levels.fetch(:main).spans)
      expect(maker.tab.spans.size).to be < full.tab.spans.size
      expect(late(maker.tab)).to be < late(full.tab)
      expect([maker.fuller?, full.fuller?]).to eq([true, false])
    end

    it "writes into its plan that it is playable, and takes a plan without a word for full" do
      drafts = [nil, :full].map { |difficulty| Maker.new(source, difficulty:, tuning: "standard").tap(&:tab).draft }
      plans = drafts.map { |draft| Arranging::Piano::Plan.parse(draft) }
      expect(plans.map(&:difficulty)).to eq([:playable, nil])
      playable, full = plans.map { |plan| Maker.new(source, plan:).tab.spans }
      expect(playable).to eq(Maker.new(source, tuning: "standard").tab.spans)
      expect(playable.size).to be < full.size
      expect(Maker.new(source, plan: plans.first, difficulty: :full).tab.spans).to eq(full)
    end

    it "lets a part be as hard as the whole" do
      part = source.excerpt(2..3)
      expect([part.whole, part.excerpt(1..1).whole]).to all(be(source.song))
      expect(part.with_pickup(0.0).whole).to be(source.song)
    end

    it "leaves music alone that is played as it is written" do
      chords = [[45, 57, 60, 64], [53, 60, 65, 69]]
      notes = Array.new(64) { |at| chords[at % 2].map { |pitch| [at * 12, at * 12 + 12, pitch] } }.flatten(1)
      maker = Maker.new(Source.new(title: "Study", song: Songs::Midi.read(midi_of(notes))))
      expect(maker.tab.spans.map { |start, _, pitch| [start, pitch] }).to(
        eq(notes.map { |start, _, pitch| [start, pitch] })
      )
      expect([maker.tab.shed, maker.fuller?]).to eq([0, false])
    end
  end

  RSpec.describe Maker, "with a tune that a plan would lose" do
    def source(right, left)
      song = Songs::Midi::Song.new(
        tracks: [right, left.sort],
        tempos: [[0.0, 60.0]],
        meters: [[0, 2, 4]],
        keys: [[0.0, -3]]
      )
      Source.new(title: "Study", song:)
    end

    # What each note of the right hand moved by, or nil where it isn't in the tab.
    def moves(tab, source)
      struck = tab.steps.to_h { |step| [step.tick, step.shape.pitches.max] }
      source.song.tracks.first.map { |tick, _, pitch| struck[tick] && struck[tick] - pitch }
    end

    # The first four measures of Grieg's Arietta, Op. 12 No. 1. The tune also moves between the beats.
    let(:arietta) {
      lengths = [24, 24, 24, 24, 24, 24, 48] * 2
      pitches = [79, 79, 79, 79, 79, 76, 77, 77, 77, 77, 77, 77, 74, 75]
      starts = lengths.each_index.map { |at| lengths.first(at).sum }
      tune = starts.zip(lengths, pitches).map { |start, length, pitch| [start, start + length, pitch] }
      chords = [[58, 63, 67, 70], [58, 63, 67, 70], *[[59, 62, 68, 71]] * 4, [58, 63, 67, 70], [58, 63, 67, 70]]
      broken = chords.flatten.each_with_index.map { |pitch, at| [at * 12, at * 12 + 12, pitch] }
      source(tune, [*broken, [0, 192, 51], [192, 384, 51]])
    }

    # From above the highest fret to low on the staff, all in one section. Two octaves down the last note is below the
    # lowest string.
    let(:wide) {
      tune = [93, 88, 84, 81, 79, 76, 74, 72, 69, 67, 64, 62].each_with_index.map { |pitch, at|
        [at * 48, at * 48 + 48, pitch]
      }
      source(tune, Array.new(6) { |half| [half * 96, half * 96 + 96, 45] })
    }

    it "keeps every note of it in one octave, and low on the neck" do
      maker = Maker.new(arietta)
      expect(moves(maker.tab, arietta).uniq.size).to eq(1)
      expect(moves(maker.tab, arietta)).not_to include(nil)
      expect(maker.tab.steps.flat_map { |step| step.shape.frets }.max).to be <= 7
    end

    it "compares it with the plan by what it would write of both" do
      compared = nil
      allow_any_instance_of(Arranging::Comparison).to(
        receive(:better?) { |_, found, planned:|
          compared = [found, planned]
          true
        }
      )
      tab = Maker.new(arietta).tab
      found, planned = compared
      expect(found.result.transpose).to eq(tab.result.transpose)
      expect(found.steps.map { |step| step.shape.pitches }).to eq(tab.steps.map { |step| step.shape.pitches })
      expect(planned.steps).not_to eq(found.steps)
    end

    it "arranges where nothing can be held in the octave of a plan" do
      maker = Maker.new(wide, difficulty: :full)
      expect(maker.tab.result.dropped).to eq([])
      expect(moves(maker.tab, wide)).to eq([-OCTAVE] * 12)
    end

    it "comes down for an easy tab, since nobody asked for a tune" do
      expect(Maker.new(arietta, difficulty: 2)).to have_attributes(tab: be_a(Tabs::Tab), easy_enough: true)
    end

    it "tries the highest notes where neither a plan nor a found tune carries enough, and takes them if they do better" do
      worth = -> (**said) { allow_any_instance_of(Arranging::Comparison).to receive_messages(**said) }
      worth.call(enough?: false, better?: true, settled?: false)
      top = Maker.new(arietta, difficulty: :full)
      expect(top.tab.markings.lead).to eq(Maker.new(arietta, tune: :top, difficulty: :full).tab.markings.lead)
      expect(top).to have_attributes(found_tune?: true, top_tune?: true, draft: nil)

      worth.call(enough?: false, better?: true, settled?: true)
      expect(Maker.new(arietta).tap(&:tab)).to have_attributes(found_tune?: true, top_tune?: false)
      worth.call(enough?: false, better?: false, settled?: false)
      expect(Maker.new(arietta).tap(&:tab)).to have_attributes(found_tune?: false, top_tune?: false)
    end

    it "says how much of the music an arrangement has" do
      expect(Maker.new(arietta).tab.text).to match(/Kept from the original: \d+ of 48 notes/)
      guitar = Source.new(title: "Study", song: Songs::Midi.read(midi_of([[0, 48, 45], [48, 96, 64]])))
      expect(Maker.new(guitar).tab.text).to include("0 notes left out as unplayable")
    end
  end

  RSpec.describe Maker, "with a tune to find" do
    # Broken chords over a bass, in E minor, on one track.
    def music(up: 0)
      notes = Array.new(64) { |at|
        pitch = at % 8 == 0 ? [40, 45, 47, 40][at / 16] : [55, 59, 64, 67, 64, 59, 55][at % 8 - 1]
        [at * 24, at * 24 + 24, pitch + up]
      }
      song = Songs::Midi::Song.new(tracks: [notes], tempos: [[0.0, 90.0]], meters: [[0, 4, 4]], keys: [[0.0, 1]])
      Source.new(title: "Study", song:)
    end

    def pitches(source, **) = Maker.new(source, tune: :found, **).levels.fetch(:main).steps.flat_map { |step|
      step.shape.pitches
    }

    it "puts a rolled chord together that comes right after a trill" do
      trill = Array.new(64) { |at| [at * 6, at * 6 + 6, 83 + at % 2] }
      chord = [[384, 392, 40], [384, 392, 47], [392, 404, 76], [392, 576, 56]]
      notes = [*trill, [0, 192, 28], [192, 384, 35], *chord].sort
      song = Songs::Midi::Song.new(tracks: [notes], tempos: [[0.0, 120.0]], meters: [[0, 4, 4]], keys: [[0.0, 4]])
      steps = Maker.new(Source.new(title: "Ending", song:), tune: :found).levels.fetch(:main).steps
      expect(steps.map(&:tick).select { |tick| tick >= 384 }).to(eq([384]))
    end

    it "leaves guitar music as it is, in its own key" do
      written = music.song.notes.map { |note| note.last.to_i }
      expect(pitches(music)).to(eq(written))
      expect(pitches(music, transpose: Arranging::Converter::AUTO)).to(eq(written))
    end

    it "arranges what a guitar can't reach, though it is on one track" do
      low = music(up: -14)
      expect(pitches(low)).to(all(be >= 38))
      expect(pitches(low)).not_to(eq(low.song.notes.map(&:last)))
    end
  end
end
