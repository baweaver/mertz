# typed: strict
# frozen_string_literal: true

module Mertz
  module Scores
    # The order in which the measures of a score are played, once its repeats and jumps are followed.
    #
    # Where the signs don't fit together, each measure comes once, and of several endings only the last.
    class Route
      extend T::Sig

      # The indexes of the measures, in the order that they are played.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      attr_reader :order

      T::Sig::WithoutRuntime.sig { params(signs: Signs, bars: T::Array[Bar]).void }
      def initialize(signs, bars:)
        @signs = signs
        @bars = bars
        @problem = T.let(Signs::Check.new(signs).problem, T.nilable(Signs::Problem))
        @place = T.let(0, Integer)
        # Where the repeat started that this is in, and which time through it is.
        @from = T.let(0, Integer)
        @time = T.let(1, Integer)
        @jumped = T.let(false, T::Boolean)
        @order = T.let(@problem ? once : walked, T::Array[Integer])
      end

      # What to say about it, in one line. count is how many measures the tab has.
      T::Sig::WithoutRuntime.sig { params(order: T::Array[Integer], count: T::Range[Integer]).returns(String) }
      def describe(order, count:)
        named = names(order)
        places = "measure#{"s" if named.match?(/\D/)} #{named} of the score"
        here = count.minmax.uniq.join("-")
        return "Plays #{places}, counted here as #{here}." unless order == @order

        problem = @problem
        if problem
          return "The repeats of this score can't be followed: in measure #{numbers.fetch(problem.index)}, " \
            "#{problem.reason}. So each measure is played once, with only the last of several endings: #{places}."
        end

        said = "Wrote out the repeats: #{places}, counted here as #{here}."
        all = numbers.first..numbers.last
        return said if passage(all) == order

        "#{said} To play what comes again only once, add --measures #{all.begin}-#{all.end}."
      end

      # The measures with these printed numbers, in the order that they are played, without what only comes again.
      # A first and a second ending that are both among them still have the music before them twice.
      T::Sig::WithoutRuntime.sig { params(wanted: T::Range[Integer]).returns(T::Array[Integer]) }
      def passage(wanted) = connected(without_loops(@order.select { |index| wanted.cover?(numbers.fetch(index)) }))

      # What to say about measures that were asked for and aren't in a passage, since the others never lead there.
      T::Sig::WithoutRuntime.sig {
        params(wanted: T::Range[Integer], order: T::Array[Integer]).returns(T.nilable(String))
      }
      def left_out(wanted, order:)
        missing = @order.uniq.select { |index| wanted.cover?(numbers.fetch(index)) } - order
        "Without #{names(missing)}, which never comes right after those." if missing.any?
      end

      # The number that the page has for each measure. The second half of a split one, such as X1, belongs to the
      # first. Numbers that go down again say nothing, and then the measures are counted.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def numbers
        @numbers ||= T.let(
          begin
            last = counted.first
            printed = @bars.map { |bar| last = bar.number[/\A\d+/]&.to_i || last }.compact
            printed.each_cons(2).all? { |one, other| T.must(one) <= T.must(other) } ? printed : counted
          end,
          T.nilable(T::Array[Integer])
        )
      end

      private

      # A piece that starts with a pickup counts from 0.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def counted
        first = T.must(@bars.first)
        from = first.downbeat < first.start ? 0 : 1
        @bars.each_index.map { |index| index + from }
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def once
        skipped = @signs.groups.flat_map { |group| T.must(group[...-1]) }
        @bars.each_index.reject { |index| skipped.any? { |ending| ending.cover?(index) } }
      end

      # Each time through counts up to a limit and the jump comes once, so this ends.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def walked
        order = T.let([], T::Array[Integer])
        while @place < @bars.size
          restart(@place) if @signs.starts.include?(@place) && @place != @from
          ending = @signs.ending_at(@place)
          skipped = !ending.nil? && !for_now?(ending)
          order << @place unless skipped
          @place = skipped ? past(ending) : following(@place, ending:)
        end

        return order if @jumped || @signs.jump.nil?

        @problem = Signs::Problem.new(
          index: T.must(@signs.jump).index,
          reason: "a jump stands where it is never reached"
        )
        once
      end

      T::Sig::WithoutRuntime.sig { params(index: Integer).void }
      def restart(index)
        @from = index
        @time = 1
      end

      # The measure after an ending that is for another time through.
      T::Sig::WithoutRuntime.sig { params(ending: Signs::Ending).returns(Integer) }
      def past(ending)
        restart(ending.last + 1) if last_of_group?(ending)
        ending.last + 1
      end

      # After a jump, the last ending is the one to take.
      T::Sig::WithoutRuntime.sig { params(ending: Signs::Ending).returns(T::Boolean) }
      def for_now?(ending) = @jumped ? last_of_group?(ending) : ending.times.include?(@time)

      T::Sig::WithoutRuntime.sig { params(ending: Signs::Ending).returns(T::Boolean) }
      def last_of_group?(ending) = @signs.groups.any? { |group| group.last.equal?(ending) }

      # Repeats are not taken again after a jump.
      T::Sig::WithoutRuntime.sig { params(index: Integer, ending: T.nilable(Signs::Ending)).returns(Integer) }
      def following(index, ending:)
        return after_jump(index) if @jumped

        if @time < @signs.times_at(index)
          @time += 1
          return @from
        end

        restart(index + 1) if @signs.ends.key?(index) || (ending && ending.last == index)
        return index + 1 unless @signs.jump&.index == index

        @jumped = true
        @signs.target
      end

      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Integer) }
      def after_jump(index)
        leave, coda = @signs.coda
        return coda if coda && leave == index

        @signs.fines.include?(index) ? @bars.size : index + 1
      end

      # Where the music comes back to a measure with nothing new on the way, it goes on from the first time there.
      T::Sig::WithoutRuntime.sig { params(order: T::Array[Integer]).returns(T::Array[Integer]) }
      def without_loops(order)
        heard = T.let(Set.new, T::Set[Integer])
        kept = T.let([], T::Array[Integer])
        place = 0
        while place < order.size
          index = T.must(order[place])
          kept << index
          heard << index
          again = T.must(order[(place + 1)..]).take_while { |other| heard.include?(other) }
          place += 1 + (place + again.size + 1 == order.size ? again.size : (again.rindex(index) || -1) + 1)
        end

        kept
      end

      # Where one measure would seem to lead into another and never does, such as a first ending into the second,
      # only the longest stretch stays.
      T::Sig::WithoutRuntime.sig { params(order: T::Array[Integer]).returns(T::Array[Integer]) }
      def connected(order)
        steps = @order.each_cons(2).to_set
        stretches = order.slice_when { |one, other| other > one && !steps.include?([one, other]) }.to_a
        stretches.max_by.with_index { |stretch, place| [stretch.size, -place] } || []
      end

      # Such as "1-8, 1-7, 9-16", or "1-18 (5 times)".
      T::Sig::WithoutRuntime.sig { params(order: T::Array[Integer]).returns(String) }
      def names(order)
        runs = order.slice_when { |one, other| other != one + 1 }
        named = runs.map { |run| [run.first, run.last].map { |index| numbers.fetch(index) }.uniq.join("-") }
        named
          .chunk_while { |one, other| one == other }
          .map { |same|
            same.one? ? same.first : "#{same.first} (#{same.size} times)"
          }
          .join(", ")
      end
    end
  end
end
