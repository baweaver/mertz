# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Height do
        # Two measures of the tune at this pitch, over a bass.
        def height(pitch)
          notes = (0...8).flat_map { |beat|
            [[beat * BEAT, beat * BEAT + BEAT, 45], [beat * BEAT, beat * BEAT + BEAT, pitch]]
          }
          described_class.new(tab_of(notes), lead: (0...8).to_h { |beat| [beat * BEAT, pitch] })
        end

        it "brings down a phrase that lies past the twelfth fret" do
          high, low = [79, 72].map { |pitch|
            height(pitch).then { |one| one.comes_down?(one.phrases.first, limit: 12) }
          }
          expect([high, low]).to(eq([true, false]))
        end

        it "knows which phrase a measure is in" do
          one = height(72)
          expect(one.phrases.flatten.map { |measure| one.phrase_of(measure).include?(measure) }).to(all(be(true)))
        end
      end
    end
  end
end
