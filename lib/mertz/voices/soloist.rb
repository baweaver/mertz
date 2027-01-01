# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Finds the one part of a song that has the tune because the others accompany it: a singer's, or an instrument's over
    # a piano.
    #
    # It goes by what the file says about its parts, and not by how they look. A guitar piece with a track for each voice,
    # or a trio for organ, has a first track that looks just like a singer's. Where a file says nothing there is
    # no soloist, since a piano piece that is taken for a song loses more than a song that is taken for a piano piece.
    class Soloist
      extend T::Sig

      # The share of its moments with one note. An instrument has two at once more often than a singer, who only
      # has them where a score prints another note to choose from: one in eight moments of Schumann's Ich grolle nicht.
      ALONE = T.let({singer: 0.85, instrument: 0.97}.freeze, T::Hash[Symbol, Float])

      # The share of the time that a part has to sound to count as one. What sounds less is a verse that was cut or
      # a few bars for a choir.
      HEARD = 0.1

      # An instrument that plays less than this adds something to a piano piece.
      LEADS = 0.25

      # Some programs end the name of a track with a zero byte.
      UNPRINTED = /[[:cntrl:]]/

      # Who can accompany a singer, and an instrument. A guitar with an instrument is a duet.
      ACCOMPANY = T.let(
        {singer: %i[keys plucked], instrument: %i[keys]}.freeze,
        T::Hash[Symbol, T::Array[Symbol]]
      )

      # The soloist of a song, or nil if there is none or more than one.
      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).returns(T.nilable(Soloist)) }
      def self.in(song)
        soloist = new(song)
        soloist if soloist.track
      end

      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).void }
      def initialize(song)
        @song = song
        @finish = T.let((song.notes.map { |_, stop, _| stop }.max || 0).to_f, Float)
        @track = T.let(found, T.nilable(Integer))
      end

      # The track with the solo part, counted from 0.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
      attr_reader :track

      # What that part is called on a page.
      T::Sig::WithoutRuntime.sig { returns(String) }
      def name
        said = track&.then { |found| @song.players.fetch(found).name.to_s.gsub(UNPRINTED, " ").split.join(" ") }.to_s
        said.empty? ? "the solo part" : said
      end

      # A song with the solo part in front, where a tune that is a part of its own is looked for. The song is this one, or
      # what became of it with its tracks in the same places.
      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).returns(Songs::Midi::Song) }
      def leading(song)
        order = [*track, *song.tracks.each_index].uniq
        ordered = song.with_tracks(order.map { |index| song.tracks.fetch(index) })
        ordered.with(dynamics: order.filter_map { |index| song.dynamics[index] })
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
      def found
        kinds = parts
        lead = %i[singer instrument].find { |kind| kinds.value?(kind) } or return
        track, *others = kinds.select { |_, kind| kind == lead }.keys
        track if others.empty? && track && accompanied?(lead, by: kinds.values - [lead]) && solo?(track, kind: lead)
      end

      # Track => who plays it, for each part that is heard.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, T.nilable(Symbol)]) }
      def parts
        heard = @song.players.each_index.select { |track| sounding(track) >= HEARD }
        kinds = heard.to_h { |track| [track, @song.players.fetch(track).kind] }
        kinds.value?(:singer) ? kinds : kinds.to_h { |track, kind| [track, singing(track) || kind] }
      end

      # A singer whose part has the name of an instrument, as in songs that somebody copied for the oboe and left the
      # words in. A piano may have the words of a carol under it, and stays a piano.
      T::Sig::WithoutRuntime.sig { params(track: Integer).returns(T.nilable(Symbol)) }
      def singing(track)
        player = @song.players.fetch(track)
        :singer if player.words && !%i[keys plucked].include?(player.kind)
      end

      # A singer may have a viola beside the piano, but nothing plays with an instrument besides one.
      T::Sig::WithoutRuntime.sig { params(lead: Symbol, by: T::Array[T.nilable(Symbol)]).returns(T::Boolean) }
      def accompanied?(lead, by:)
        usual = ACCOMPANY.fetch(lead)
        lead == :singer ? by.intersect?(usual) : by.any? && (by - usual).empty?
      end

      T::Sig::WithoutRuntime.sig { params(track: Integer, kind: Symbol).returns(T::Boolean) }
      def solo?(track, kind:)
        # A score may print the note for another verse beside the first, with another length.
        struck = @song.tracks.fetch(track).group_by(&:first).values.map { |notes| notes.uniq(&:last) }
        alone = struck.count(&:one?).fdiv(struck.size)
        alone >= ALONE.fetch(kind) && (kind == :singer || sounding(track) >= LEADS)
      end

      # The share of the piece in which a track sounds.
      T::Sig::WithoutRuntime.sig { params(track: Integer).returns(Float) }
      def sounding(track)
        reached = T.let(0, Songs::Midi::Tick)
        length = @song.tracks.fetch(track).sort.sum { |start, stop, _|
          from = [start, reached].max
          reached = [stop, reached].max
          reached - from
        }
        length.to_f / @finish
      end
    end
  end
end
