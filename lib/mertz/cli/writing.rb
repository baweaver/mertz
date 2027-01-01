# typed: strict
# frozen_string_literal: true

module Mertz
  class CLI
    # The commands that find chords and lines to write.
    class Writing < Command
      extend T::Sig

      # How many results to print when no limit is given.
      VOICINGS_SHOWN = 8
      BLENDS_SHOWN = 20

      # Nil if the command isn't one of these.
      T::Sig::WithoutRuntime.sig { override.params(command: String).returns(T.nilable(Answer)) }
      def answer(command)
        case command
        when "voicings"
          voicings
        when "blend"
          blend
        when "fill"
          fill
        when "bass"
          bass
        when "harmonize"
          harmonize
        when "thin"
          thin
        end
      end

      private

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def voicings
        chord, = read_chord(argument(0, what: "a chord"))
        melody, bass = [@options.melody, @options.bass].map { |name| Theory::Pitch.parse(name) if name }
        found = board.voicings(
          chord,
          melody:,
          bass:,
          sizes:,
          limit: @options.limit || VOICINGS_SHOWN
        )
        raise Error, "No playable shape for #{chord} with those limits" if found.empty?

        lines = found.map do |voicing|
          missing = " leaves out the #{voicing.missing.join(" and ")}" if voicing.missing.any?
          format("%-16s %-22s%s", voicing.shape, voicing.pitches.join(" "), missing)
        end

        Answer.new(lines:, data: found.map { |voicing| describe(voicing) })
      end

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def blend
        from, from_shape = read_chord(argument(0, what: "two chords"))
        to, to_shape = read_chord(argument(1, what: "two chords"))
        check_blend_options
        only, style = @options.strategies, @options.style
        key = Theory::Key.parse(T.must(@options.key)) if @options.key
        blender = Harmonizing::Blender.new(fretboard: board, key:, voices: sizes)
        blends = blender.blend(from:, to:, only:, style:, from_shape:, to_shape:)
        raise Error, "None of those strategies connects #{from} to #{to}" if blends.empty?

        blends = blends.first(@options.limit || BLENDS_SHOWN)
        Answer.new(
          lines: blends.flat_map { |blend| blend_lines(blend) },
          data: blends.map { |blend| blend_data(blend) }
        )
      end

      T::Sig::WithoutRuntime.sig { void }
      def check_blend_options
        known = Harmonizing::Blender::STRATEGIES.map(&:name)
        unknown = (@options.strategies || []) - known
        if unknown.any?
          raise Error, "Unknown strategy: #{unknown.join(", ")}. Choose from: #{known.join(", ")}"
        end

        style = @options.style
        if style && !Harmonizing::Blender::STYLES.include?(style)
          raise Error, "Unknown style: #{style}. Choose from: #{Harmonizing::Blender::STYLES.join(", ")}"
        end
      end

      T::Sig::WithoutRuntime.sig { params(blend: Harmonizing::Blend).returns(T::Array[String]) }
      def blend_lines(blend)
        steps = blend.steps.map do |step|
          parts = []
          parts << "hold #{step.held.join(" ")}" if step.held.any?
          parts << "move #{step.moved.join(", ")}" if step.moved.any?
          "    #{parts.join("; ")}"
        end

        [
          "#{blend.strategy.name}: #{blend.strategy.summary}",
          "  #{blend.voicings.join("  ->  ")}",
          *steps,
          ""
        ]
      end

      T::Sig::WithoutRuntime.sig { params(blend: Harmonizing::Blend).returns(T::Hash[Symbol, T.untyped]) }
      def blend_data(blend)
        {
          strategy: blend.strategy.name,
          styles: blend.strategy.styles,
          cost: blend.cost,
          voicings: blend.voicings.map { |voicing| describe(voicing) },
          steps: blend.steps.map { |step| {held: step.held, moved: step.moved} }
        }
      end

      # The file that was asked for, if it can be one.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(String)) }
      def score_to_write
        path, *others = @options.files
        raise Error, "This writes one score, so give -o once" if others.any?

        check_outputs(@options.files, from: @arguments, kinds: %w[.musicxml .xml])
        path
      end

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def fill
        path = score_to_write
        music = score
        named = @options.chords
        harmonies = Harmonizing::ChordFiller.harmonies_from(named.split("|").map(&:strip), score: music) if named
        filler = Harmonizing::ChordFiller.new(music, fretboard: board, harmonies:, voices: @options.voices || 2)
        filler.write(path, rhythm: @options.rhythm) if path
        Answer.new(
          lines: filler.fillings.map(&:to_s) + added_note(path),
          data: filler.fillings.map { |filling| filling_data(filling) }
        )
      end

      T::Sig::WithoutRuntime.sig { params(filling: Harmonizing::Filling).returns(T::Hash[Symbol, T.untyped]) }
      def filling_data(filling)
        {
          bar: filling.harmony.bar.number,
          beat: filling.harmony.beat.to_f,
          chord: filling.harmony.chord.to_s,
          add: filling.pitches.map(&:to_s),
          missing: filling.missing
        }
      end

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def bass
        path = score_to_write
        writer = Harmonizing::BassWriter.new(score, fretboard: board)
        writer.write(path) if path
        Answer.new(
          lines: writer.notes.map { |note| bass_line(note) } + added_note(path),
          data: writer.notes.map { |note| bass_data(note) }
        )
      end

      T::Sig::WithoutRuntime.sig { params(note: Harmonizing::BassNote).returns(String) }
      def bass_line(note)
        format(
          "bar %-4s beat %-4s %-9s %s",
          note.harmony.bar.number,
          beat_name(note.harmony.beat),
          note.harmony.chord,
          note.pitch ? "#{note.pitch} (#{note.reason})" : "no note: #{note.reason}"
        )
      end

      T::Sig::WithoutRuntime.sig { params(note: Harmonizing::BassNote).returns(T::Hash[Symbol, T.untyped]) }
      def bass_data(note)
        {
          bar: note.harmony.bar.number,
          beat: note.harmony.beat.to_f,
          chord: note.harmony.chord.to_s,
          bass: note.pitch&.to_s,
          reason: note.reason
        }
      end

      T::Sig::WithoutRuntime.sig { params(path: T.nilable(String)).returns(T::Array[String]) }
      def added_note(path) = path ? ["Wrote #{path}. Added notes are in parentheses."] : []

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def harmonize
        names = argument(0, what: "a bass line, such as \"C D E F\"").split
        line = names.map { |name| Theory::PitchClass[name.sub(/\d+\z/, "")].number }
        chords = Theory::RuleOfTheOctave.harmonize(line, key: Theory::Key.parse(@options.key || "C"))
        Answer.new(
          lines: names.zip(chords).map { |name, chord| format("%-4s %s", name, chord) },
          data: names.zip(chords).map { |name, chord| {bass: name, chord: chord.to_s} }
        )
      end

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def thin
        text = argument(0, what: "the notes of a chord, such as \"G2 D3 G3\"")
        pitches = text.split.map { |name| Theory::Pitch.parse(name) }
        names = pitches.to_h { |pitch| [pitch.midi, pitch.to_s] }
        most = @options.voices || Harmonizing::Thinner::MOST_NOTES
        thinned = Harmonizing::Thinner.thin(pitches.map(&:midi), fretboard: board, most:)
        kept = thinned.kept.map { |midi| names[midi] }
        dropped = thinned.dropped.map { |midi, reason| {note: names[midi], why: reason} }
        Answer.new(
          lines: [
            "#{thinned.chord}: keep #{kept.join(" ")} as #{thinned.shape}",
            *dropped.map { |note| "drop #{note[:note]}, #{note[:why]}" }
          ],
          data: {chord: thinned.chord.to_s, shape: thinned.shape.to_s, kept:, dropped:}
        )
      end
    end
  end
end
