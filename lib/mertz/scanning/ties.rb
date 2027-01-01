# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Decides which notes are held over. The second model says it of notes under a slur too, so there has to be an arc
    # from one note to the next of the same pitch, or at least nothing that says otherwise: short ties are easily missed.
    class Ties
      extend T::Sig

      # Notes to look through for the one that it is held over to.
      LATER = 12

      # In spaces: how far above or below a note its tie may be, and how far both ends may be from the notes.
      RISE = 2.0
      BEFORE = 0.5
      AFTER = 1.5

      # A note that is this many spaces away and isn't the next one is another note.
      FAR = 6.0

      # The end of a staff, where a tie goes on to the next.
      EDGE = 3.0

      # A note, and the one that it may be held over to. direct says that nothing is between them.
      class Pair < T::Struct
        const :first, Event
        const :second, Event
        const :direct, T::Boolean
      end

      # arcs are the slurs and ties of the page, and staves those that the marks are numbered by.
      T::Sig::WithoutRuntime.sig { params(arcs: T::Array[Mark], staves: T::Array[Staff]).void }
      def initialize(arcs, staves:)
        @arcs = arcs
        @staves = staves
      end

      # line is a voice through all bars of a page.
      T::Sig::WithoutRuntime.sig { params(line: T::Array[Event]).void }
      def apply(line)
        pairs(line).each do |pair|
          held = held?(pair)
          pair.first.tied = held
          next unless held

          pair.second.continues = true
          pair.second.alteration = pair.first.alteration
        end
      end

      private

      T::Sig::WithoutRuntime.sig { params(line: T::Array[Event]).returns(T::Array[Pair]) }
      def pairs(line)
        line.each_with_index.flat_map do |event, index|
          later = T.must(line[index + 1, LATER])
          event.chord.select(&:tied).filter_map { |note| pair(note, later:) }
        end
      end

      # Nil if there is nothing that it could be held over to.
      T::Sig::WithoutRuntime.sig { params(note: Event, later: T::Array[Event]).returns(T.nilable(Pair)) }
      def pair(note, later:)
        note.tied = false
        chord = later.find { |event| event.chord.any? { |other| same?(note, other) } } or return
        Pair.new(
          first: note,
          second: T.must(chord.chord.find { |other| same?(note, other) }),
          direct: chord.equal?(later.first)
        )
      end

      T::Sig::WithoutRuntime.sig { params(note: Event, other: Event).returns(T::Boolean) }
      def same?(note, other) = other.note? && other.key == note.key

      T::Sig::WithoutRuntime.sig { params(pair: Pair).returns(T::Boolean) }
      def held?(pair)
        arcs = @arcs.select { |arc| arc.staff == pair.first.mark.staff && beside?(arc, pair.first) }
        return true if arcs.any? { |arc| ends_at?(arc, pair) }

        arcs.empty? && (pair.direct || !far?(pair))
      end

      T::Sig::WithoutRuntime.sig { params(arc: Mark, note: Event).returns(T::Boolean) }
      def beside?(arc, note)
        space, box = space_of(note), note.mark.box
        [arc.box.top - note.mark.y, note.mark.y - arc.box.bottom].max <= RISE *
          space &&
          arc.box.left.between?(box.left - BEFORE * space, box.right + AFTER * space)
      end

      T::Sig::WithoutRuntime.sig { params(arc: Mark, pair: Pair).returns(T::Boolean) }
      def ends_at?(arc, pair)
        space, box = space_of(pair.first), pair.second.mark.box
        return arc.box.right >= staff_of(pair.first).right - EDGE * space if across?(pair)

        arc.box.right.between?(box.left - AFTER * space, box.right + BEFORE * space)
      end

      T::Sig::WithoutRuntime.sig { params(pair: Pair).returns(T::Boolean) }
      def far?(pair) = across?(pair) ||
        pair.second.mark.box.left -
        pair.first.mark.box.right > FAR *
        space_of(pair.first)

      # Whether the second note is in another system.
      T::Sig::WithoutRuntime.sig { params(pair: Pair).returns(T::Boolean) }
      def across?(pair) = staff_of(pair.first).system != staff_of(pair.second).system

      T::Sig::WithoutRuntime.sig { params(note: Event).returns(Staff) }
      def staff_of(note) = T.must(@staves[T.must(note.mark.staff)])

      T::Sig::WithoutRuntime.sig { params(note: Event).returns(Float) }
      def space_of(note) = staff_of(note).space
    end
  end
end
