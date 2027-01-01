# typed: strict
# frozen_string_literal: true

module Mertz
  module Scores
    # What a score says about the order of its measures: repeats, endings, and signs such as D.C. al Fine.
    # Measures count from 0 here, as in Bar#index. Every part may have the same signs.
    class Signs
      extend T::Sig

      # The measures under one bracket, and for which times through they are.
      class Ending < T::Struct
        extend T::Sig

        const :first, Integer
        const :last, Integer
        const :times, T::Array[Integer]

        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Boolean) }
        def cover?(index) = index.between?(first, last)
      end

      # Back to the beginning or to the sign, and what the words say comes after that.
      class Jump < T::Struct
        const :index, Integer
        const :to_segno, T::Boolean
        const :aim, T.nilable(Symbol)
      end

      # Music between two repeat signs is played twice if the score doesn't say how often.
      USUAL_TIMES = 2

      # A bracket for several times through says "1, 2", "1 2" or "1-3".
      SPAN = T.let(/(\d+)(?:\s*-\s*(\d+))?/, Regexp)

      # Where repeats start, and where they end with how often to play them.
      T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
      attr_reader :starts

      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
      attr_reader :ends

      # Endings that follow each other directly are one group.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Ending]]) }
      attr_reader :groups

      T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
      attr_reader :fines

      T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
      attr_reader :segnos

      # After which measures it says To Coda.
      T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
      attr_reader :leaving

      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Jump]) }
      attr_reader :jumps

      # A measure with a repeat sign in the middle of it.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
      attr_reader :middle

      # size is the number of measures.
      T::Sig::WithoutRuntime.sig { params(document: REXML::Document, size: Integer).void }
      def initialize(document, size:)
        @starts = T.let(Set.new, T::Set[Integer])
        @ends = T.let({}, T::Hash[Integer, Integer])
        @fines = T.let(Set.new, T::Set[Integer])
        @brackets = T.let({}, T::Hash[Integer, T::Array[Integer]])
        @closed = T.let(Set.new, T::Set[Integer])
        @segnos = T.let(Set.new, T::Set[Integer])
        # Where each coda sign says that something starts, and the measure that it stands in.
        @codas = T.let({}, T::Hash[Integer, Integer])
        @leaving = T.let(Set.new, T::Set[Integer])
        @jumps = T.let({}, T::Hash[Integer, Jump])
        @middle = T.let(nil, T.nilable(Integer))
        document.root.get_elements("part").each { |part| read_part(part) }
        forget_after(size)
        @groups = T.let(grouped(endings), T::Array[T::Array[Ending]])
      end

      # Whether there is anything that changes the order.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def any? = [@starts, @ends, @brackets, @jumps].any?(&:any?) || !@middle.nil?

      T::Sig::WithoutRuntime.sig { returns(T.nilable(Jump)) }
      def jump = @jumps.values.first

      # The measure that the jump goes to.
      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def target
        jump = self.jump()
        jump&.to_segno ? @segnos.select { |index| index <= jump.index }.max || 0 : 0
      end

      # After which measure to go to the coda, and where that starts.
      T::Sig::WithoutRuntime.sig { returns(T.nilable([Integer, Integer])) }
      def coda
        # The symbol next to To Coda is not where the coda starts.
        codas = @codas.reject { |_, stands| @leaving.include?(stands) }
        leave = @leaving.min || (codas.values.min if codas.size > 1) or return
        starts = codas.keys.select { |index| index > leave }.min
        [leave, starts] if starts
      end

      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T.nilable(Ending)) }
      def ending_at(index) = @groups.flatten.find { |ending| ending.cover?(index) }

      # How often a repeat is played that ends here. A single ending is for all times but the last.
      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Integer) }
      def times_at(index)
        times = @ends[index] or return 1
        group = @groups.find { |endings| endings.any? { |ending| ending.cover?(index) } } or return times
        most = T.must(group.flat_map(&:times).max)
        group.one? ? most + 1 : most
      end

      private

      # Nothing starts after the last measure.
      T::Sig::WithoutRuntime.sig { params(size: Integer).void }
      def forget_after(size)
        [@starts, @segnos].each { |places| places.select! { |index| index < size } }
        @codas.select! { |index, _| index < size }
      end

      T::Sig::WithoutRuntime.sig { params(part: REXML::Element).void }
      def read_part(part)
        measures = elements(part).select { |element| element.name == "measure" }
        measures.each_with_index do |measure, index|
          inside = elements(measure)
          last_note = inside.rindex { |element| element.name == "note" } || inside.size
          inside.each_with_index do |element, place|
            case element.name
            when "barline"
              read_barline(element, index:)
            when "direction", "sound"
              read_direction(element, index:, following: place > last_note ? index + 1 : index)
            end
          end
        end
      end

      T::Sig::WithoutRuntime.sig { params(barline: REXML::Element, index: Integer).void }
      def read_barline(barline, index:)
        left = barline.attributes["location"] == "left"
        following = left ? index : index + 1
        elements(barline).each do |element|
          case element.name
          when "repeat"
            @middle ||= index if barline.attributes["location"] == "middle"
            read_repeat(element, before: following - 1, following:)
          when "ending"
            read_ending(element, index:, before: following - 1)
          when "segno"
            @segnos << following
          when "coda"
            @codas[following] = index
          end
        end
      end

      T::Sig::WithoutRuntime.sig { params(repeat: REXML::Element, before: Integer, following: Integer).void }
      def read_repeat(repeat, before:, following:)
        return @starts << following if repeat.attributes["direction"] == "forward"
        # Nothing comes before the first measure.
        return if before.negative?

        @ends[before] = [(repeat.attributes["times"] || USUAL_TIMES).to_i, USUAL_TIMES].max
      end

      T::Sig::WithoutRuntime.sig { params(ending: REXML::Element, index: Integer, before: Integer).void }
      def read_ending(ending, index:, before:)
        return @closed << before unless ending.attributes["type"] == "start"

        @brackets[index] ||= ending.attributes["number"].to_s.scan(SPAN).flat_map { |first, last|
          # A damaged file may count to a million here.
          (first.to_i..(last || first).to_i).first(Check::MOST_TIMES + 1)
        }
      end

      # following is the measure that a sign belongs to if it marks where something starts.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, index: Integer, following: Integer).void }
      def read_direction(element, index:, following:)
        direction = Direction.read(element)
        jump = direction.jump(index)
        @jumps[index] = jump if jump && !@jumps[index]&.aim
        @fines << index if direction.fine?
        @segnos << following if direction.segno?
        @leaving << index if direction.to_coda?
        @codas[following] = index if direction.coda?
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Ending]) }
      def endings
        firsts = @brackets.keys.sort
        firsts.each_with_index.map do |first, place|
          Ending.new(first:, last: end_of(first, before: firsts[place + 1]), times: @brackets.fetch(first))
        end
      end

      # Where a bracket ends. If nothing says so, it goes up to its repeat sign, or is one measure long.
      T::Sig::WithoutRuntime.sig { params(first: Integer, before: T.nilable(Integer)).returns(Integer) }
      def end_of(first, before:)
        limit = [before, @starts.select { |index| index > first }.min].compact.min
        [@closed, @ends.keys].each do |places|
          last = places.select { |index| index >= first && (limit.nil? || index < limit) }.min
          return last if last
        end

        first
      end

      T::Sig::WithoutRuntime.sig { params(endings: T::Array[Ending]).returns(T::Array[T::Array[Ending]]) }
      def grouped(endings) = endings.slice_when { |one, other| other.first > one.last + 1 }.to_a

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element).returns(T::Array[REXML::Element]) }
      def elements(element) = element.children.grep(REXML::Element)
    end
  end
end

require_relative "signs/direction"
require_relative "signs/check"
