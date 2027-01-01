# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Finds the signs on a page with the first model. It sees them best when the lines of a staff are a certain distance
    # apart, so it looks twice: once to find out how large the music is, and then at the right size.
    class Finder
      extend T::Sig

      # Pixels between two lines of a staff that the model sees best.
      SPACE = 10.6

      # The longer side of a page at first, and what it may be after that.
      FIRST_LENGTH = 2048
      LENGTHS = T.let((640..4096), T::Range[Integer])

      # Marks that are less likely than this are nothing.
      LEAST = 0.05

      # A bar that says how large the staff is has to be this likely.
      CLEAR = 0.5

      # A staff is this many spaces high.
      STAFF = 4

      # Marks of one name that share more than this are the same mark.
      DUPLICATE = 0.7

      # Where the answers about a note begin in what the model says, and how many there are.
      PLACES = T.let((0...50), T::Range[Integer])
      STEMS = T.let((50...54), T::Range[Integer])
      DOTS = T.let((54...59), T::Range[Integer])
      GRACES = T.let((59...62), T::Range[Integer])
      VOICES = T.let((62...71), T::Range[Integer])

      # A place at the very end of what the model can name isn't one.
      FARTHEST = 22

      # Voices after the fourth count as the fourth, and so does a fourth dot as the third.
      MOST = 4

      # What a mark needs to have to be asked about its place and its dots.
      ASKED = T.let(%w[note rest mRest multiRest].freeze, T::Array[String])

      T::Sig::WithoutRuntime.sig { params(files: Files).void }
      def initialize(files: Files.new)
        @model = T.let(files.model(Files::FINDER), T.untyped)
      end

      T::Sig::WithoutRuntime.sig { params(page: Page).returns(T::Array[Mark]) }
      def call(page)
        first = look(page, length: FIRST_LENGTH)
        space = space_of(first) or return []

        length = (page.longest * SPACE / space / Page::MULTIPLE).round * Page::MULTIPLE
        length = length.clamp(LENGTHS)
        Merging.new(length == FIRST_LENGTH ? first : look(page, length:)).call
      end

      private

      # Pixels between two lines, from the bars that are clear. Nil on a page without music.
      T::Sig::WithoutRuntime.sig { params(marks: T::Array[Mark]).returns(T.nilable(Float)) }
      def space_of(marks)
        heights = marks.select { |mark| mark.bar? && mark.odds >= CLEAR }.map { |mark| mark.box.height }.sort
        heights[heights.size / 2]&.fdiv(STAFF)
      end

      T::Sig::WithoutRuntime.sig { params(page: Page, length: Integer).returns(T::Array[Mark]) }
      def look(page, length:)
        boxes, scores, names, answers = @model.run(nil, {page: [[page.pixels(length)]]})
        seen = scores.each_index.select { |index| scores[index] > LEAST }.sort_by { |index| -scores[index] }
        scale = page.longest.fdiv(length)
        marks = seen.map { |index|
          box = Box.new(**%i[left top right bottom].zip(boxes[index].map { |side| side * scale }).to_h)
          Mark.new(
            names: {names[index] => 1.0},
            odds: scores[index],
            traits: traits(names[index], answers[index]),
            box:
          )
        }
        single(marks)
      end

      # Without those that lie on a likelier one of the same name.
      T::Sig::WithoutRuntime.sig { params(marks: T::Array[Mark]).returns(T::Array[Mark]) }
      def single(marks)
        marks.group_by(&:name).values.flat_map do |same|
          same.each_with_object(T.let([], T::Array[Mark])) do |mark, kept|
            kept << mark if kept.none? { |other| other.box.overlap(mark.box) > DUPLICATE }
          end
        end
      end

      T::Sig::WithoutRuntime.sig { params(name: Integer, answers: T::Array[Float]).returns(T.nilable(Traits)) }
      def traits(name, answers)
        return unless ASKED.include?(Vocabulary.family(Vocabulary::SIGNS.fetch(name)))

        odds = Weighing.odds(T.must(answers[PLACES]))
        best = T.must(odds.each_with_index.max_by(&:first)).last
        place = best - 1 - Vocabulary::FARTHEST unless best.zero?
        none, *dots = Weighing.odds(T.must(answers[DOTS]))
        Traits.new(
          place: (place if place && place.abs < FARTHEST),
          place_odds: T.must(odds[best]),
          dots: [none, dots[0], dots[1], dots.drop(2).sum].map(&:to_f),
          voices: folded(Weighing.odds(T.must(answers[VOICES])).drop(1)),
          graces: Weighing.odds(T.must(answers[GRACES])),
          stems: Weighing.shares(Weighing.odds(T.must(answers[STEMS])).drop(1))
        )
      end

      T::Sig::WithoutRuntime.sig { params(odds: T::Array[Float]).returns(T::Array[Float]) }
      def folded(odds) = Weighing.shares([*odds.first(MOST - 1), odds.drop(MOST - 1).sum(0.0)])
    end
  end
end
