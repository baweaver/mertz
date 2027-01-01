# typed: strict
# frozen_string_literal: true

module Mertz
  module Scores
    class Signs
      # Something that keeps the signs from being followed, and where.
      class Problem < T::Struct
        const :index, Integer
        const :reason, String
      end

      # Whether the signs of a score fit together.
      class Check
        extend T::Sig

        # No composer asks for more, and a damaged file could ask for a million.
        MOST_TIMES = 20

        T::Sig::WithoutRuntime.sig { params(signs: Signs).void }
        def initialize(signs)
          @signs = signs
        end

        # The first one that there is.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Problem)) }
        def problem = repeat_problem || ending_problem || jump_problem

        private

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Problem)) }
        def repeat_problem
          middle = @signs.middle
          return Problem.new(index: middle, reason: "a repeat sign stands inside the measure") if middle

          often = ends.keys.find { |index| ends.fetch(index) > MOST_TIMES }
          return Problem.new(index: often, reason: "a repeat goes on for #{ends[often]} times") if often

          unfinished = unfinished_start
          Problem.new(index: unfinished, reason: "a repeat starts that has no end") if unfinished
        end

        # A start that is followed by another, or by nothing. An end without a start is fine: it goes back to
        # the end of the repeat before it, or to the beginning.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        def unfinished_start
          starts = @signs.starts.sort
          starts.each_with_index do |start, place|
            following = starts[place + 1]
            return start if ends.keys.none? { |index| index >= start && (following.nil? || index < following) }
          end

          nil
        end

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Problem)) }
        def ending_problem
          @signs.groups.each do |group|
            reason = unrepeated(group) || misnumbered(group) || crossed(group)
            return Problem.new(index: T.must(group.first).first, reason:) if reason
          end

          nil
        end

        # The last of several needs no repeat sign, and a single one does.
        T::Sig::WithoutRuntime.sig { params(group: T::Array[Ending]).returns(T.nilable(String)) }
        def unrepeated(group)
          repeated = group.one? ? group : T.must(group[...-1])
          "an ending has no repeat sign" unless repeated.all? { |ending| ends.key?(ending.last) }
        end

        T::Sig::WithoutRuntime.sig { params(group: T::Array[Ending]).returns(T.nilable(String)) }
        def misnumbered(group)
          times = group.flat_map(&:times)
          return if times.any? && times.sort == (1..times.size).to_a && group.none? { |ending| ending.times.empty? }

          "the endings aren't numbered from 1 up"
        end

        T::Sig::WithoutRuntime.sig { params(group: T::Array[Ending]).returns(T.nilable(String)) }
        def crossed(group)
          inside = (T.must(group.first).first..T.must(group.last).last)
          ended = ends.keys.select { |index| inside.cover?(index) } - group.map(&:last)
          started = @signs.starts.select { |index| inside.cover?(index) && index > inside.begin }
          "a repeat sign stands inside an ending" if ended.any? || started.any?
        end

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Problem)) }
        def jump_problem
          jump = @signs.jump or return
          return Problem.new(index: jump.index, reason: "one of several jumps stands") if @signs.jumps.size > 1

          missing = missing_for(jump)
          Problem.new(index: jump.index, reason: "a jump leads to a #{missing} that isn't there") if missing
        end

        T::Sig::WithoutRuntime.sig { params(jump: Jump).returns(T.nilable(String)) }
        def missing_for(jump)
          return "sign" if jump.to_segno && @signs.segnos.none? { |index| index <= jump.index }
          return "Fine" if jump.aim == :fine && @signs.fines.empty?

          "Coda" if @signs.coda.nil? && (jump.aim == :coda || @signs.leaving.any?)
        end

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
        def ends = @signs.ends
      end
    end
  end
end
