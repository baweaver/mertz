# frozen_string_literal: true

# Makes the signs of a page without a picture. A staff has its middle line at a height of 100 unless told otherwise, and
# 10 pixels between two lines.
module PrintedPage
  SCANNING = Mertz::Scanning

  def box(left, top, width: 10, height: 10) = SCANNING::Box.new(
    left: left.to_f,
    top: top.to_f,
    right: (left + width).to_f,
    bottom: (top + height).to_f
  )

  def mark(name, x: 0, y: 100, odds: 1.0, traits: nil, width: 10, height: 10)
    place = box(x - width / 2.0, y - height / 2.0, width:, height:)
    SCANNING::Mark.new(names: {SCANNING::Vocabulary::INDEX.fetch(name) => 1.0}, odds:, traits:, box: place)
  end

  def bar(from, to, y: 100, odds: 1.0) = mark("measure", x: (from + to) / 2.0, y:, width: to - from, height: 40, odds:)

  def staff(bars, y: 100)
    SCANNING::Staff.new(
      space: 10.0,
      top: y - 20.0,
      bottom: y + 20.0,
      left: bars.first.box.left,
      right: bars.last.box.right,
      bars:
    )
  end

  # What the second model says. at is the start in quarter notes, and sure how certain that is.
  def reading(name, at: 0, sure: 0.98, place: 0, voice: 1, **said)
    ticks = (at * 48).to_i
    chances = SCANNING::Chances.new(
      tuplets: said.delete(:tuplets) || [1.0, *[0.0] * 7],
      meters: said.delete(:meters) || [1.0 / 24] * 24,
      beats: odds(16, best: ticks / 48, sure:),
      parts: odds(48, best: ticks % 48, sure:),
      alteration: said.delete(:alteration_odds) || 0.9
    )
    opening = SCANNING::Opening.new(**%i[key clef meter].to_h { |one| [one, said.delete(one)] })
    usual = {odds: 1.0, dots: 0, tuplet: nil, alteration: :key, grace: false, chord: false, tied: false}
    SCANNING::Reading.new(name:, place:, voice:, chances:, opening:, **usual, **said)
  end

  def event(name = "note_quarter", x: 0, y: 100, key: 34, **said)
    SCANNING::Event.new(
      mark: mark(name, x:, y:),
      reading: reading(name, **said),
      key:,
      tuplet: said[:tuplet],
      tied: said[:tied] || false
    )
  end

  private

  def odds(count, best:, sure:) = Array.new(count) { |index| index == best ? sure : (1 - sure) / (count - 1) }
end
