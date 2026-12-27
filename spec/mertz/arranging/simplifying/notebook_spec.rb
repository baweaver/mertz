# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Notebook do
        let(:tab) {
          tab_of((0...8).flat_map { |beat| [45, 57, 64].map { |pitch| [beat * BEAT, beat * BEAT + BEAT, pitch] } })
        }
        let(:notebook) { described_class.new(tab) }
        let(:spans) { (0...8).flat_map { |beat| [45, 64].map { |pitch| [beat * BEAT, beat * BEAT + BEAT, pitch] } } }

        it "fingers the same notes once" do
          first = notebook.fingered(spans, lead: {}, shed: 8)
          expect(first.steps.map { |step| step.shape.pitches.sort }.uniq).to(eq([[45, 64]]))
          expect(notebook.fingered(spans.map(&:dup), lead: {}, shed: 8)).to(equal(first))
          expect(notebook.fingered(spans.drop(2), lead: {}, shed: 10)).not_to(equal(first))
        end

        it "finds moments as hard as a grade does, at any tempo" do
          slow = Songs::Clock.new(tab.clock.tempos.map { |tick, bpm| [tick, bpm / 2] })
          [tab.clock, slow, tab.clock].each do |clock|
            expect(notebook.strain(tab.steps, clock:)).to(eq(Grading::Grade.for(tab.steps, clock:).strain))
          end
        end
      end
    end
  end
end
