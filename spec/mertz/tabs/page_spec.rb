# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Page do
      it "prints a heading in letters that the font lacks, next to a tempo" do
        tab = tab_of([[0, BAR, 64], [BAR, 2 * BAR, 65]])
        cues = [0, BAR].map { |tick| Cue.new(tick:, words: "Мoderato ♩") }
        marked = Tab.new(
          title: tab.title,
          result: tab.result,
          measures: tab.measures,
          key: tab.key,
          grids: tab.grids,
          clock: Songs::Clock.new([[0, 60.0], [BAR, 120.0]]),
          markings: Markings.new(cues:),
          note_count: 2,
          corrected: 0
        )
        expect(Page.new(marked).to_pdf).to start_with("%PDF")
      end
    end
  end
end
