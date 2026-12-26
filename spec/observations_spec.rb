# typed: false
# frozen_string_literal: true

require_relative "../corpus/observations"

RSpec.describe Corpus::Observations do
  it "has every weight that the app uses" do
    expect(described_class.outdated).to(eq([]))
  end

  it "gets the level of four pieces in five right to one" do
    expect(described_class::Levels.right).to(be >= 0.8)
  end

  it "finds phrases in songs that it wasn't fitted to" do
    expect(described_class::Phrases.found(described_class::Phrases.half(1))).to(be > 0.6)
  end

  it "finds more of a tune than the highest notes do, in songs that it wasn't fitted to" do
    tunes = described_class::Tunes
    [false, true].each do |heard|
      songs = tunes.half(1, heard:)
      by_height = tunes.found(songs) { |song| tunes.highest(song) }
      expect(tunes.found(songs) { |song| song.voice.places }).to(be > by_height + 0.1)
    end
  end

  it "tells lively from calm, and light from dark" do
    expect(described_class::Characters.right(:lively)).to(be > 0.8)
    expect(described_class::Characters.right(:light)).to(be > 0.75)
  end
end
