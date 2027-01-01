# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Where a pianist's right hand only runs on, and the left one has the tune, as in the middle of Chopin's "Wrong Note"
    # étude and of Rachmaninoff's Élégie, Op. 3 No. 1.
    #
    # BrokenChords finds figures over anything slower, and mostly that is a bass. A tune is longer than a few notes, and
    # goes by step more often than a bass does. Where the figure is in both hands, the tune may well be a part of it.
    # Of 65 scores with such a figure seven have all three, and in at least five of those the left hand sings.
    module TuneBelow
      extend T::Sig

      # The share of a figure that the right hand has.
      ALONE = 0.75

      # The notes that sing under it, at least.
      NOTES = 8

      # The share of their moves that are steps, under single notes. It is 0.45 in the étude, and 0.34 in the bass of
      # Bach's Prelude BWV 924. Nobody takes chords that rock for a tune, so under those any line will do, as
      # RockingChords has it.
      STEPS = 0.36

      # What runs on above a tune, as where the notes start and their pitch. lead are the tracks of the right hand.
      T::Sig::WithoutRuntime.sig {
        params(song: Songs::Midi::Song, lead: T::Array[Integer]).returns(T::Set[Strike])
      }
      def self.figures(song, lead:)
        notes = song.quantised.first.sort
        singing = notes.select { |note| BrokenChords.long?(note) }
        right = lead.flat_map { |track| T.must(song.snapped[track]) }.to_set { |start, _, pitch| [start, pitch] }
        BrokenChords
          .figures(notes, singing:)
          .select { |run| alone?(run, right:) && sung?(run, BrokenChords.under(run, singing)) }
          .flat_map { |run| BrokenChords.strikes(run, singing:) }
          .to_set
      end

      # Whether nearly all of a figure is in the right hand.
      T::Sig::WithoutRuntime.sig { params(run: RockingChords::Run, right: T::Set[Strike]).returns(T::Boolean) }
      def self.alone?(run, right:)
        notes = run.flatten(1)
        notes.count { |start, _, pitch| right.include?([start, pitch]) } >= ALONE * notes.size
      end

      # Whether these notes under a figure are a tune.
      T::Sig::WithoutRuntime.sig { params(run: RockingChords::Run, notes: T::Array[Span]).returns(T::Boolean) }
      def self.sung?(run, notes)
        tops = notes.group_by(&:first).values.map { |moment| T.must(moment.map(&:last).max) }
        chords = run.all? { |moment| moment.size >= RockingChords::FEWEST }
        tops.size >= NOTES && (chords ? RockingChords.line?(notes) : RockingChords.steps(tops) >= STEPS)
      end

      private_class_method :alone?, :sung?
    end
  end
end
