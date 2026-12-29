# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Lettering do
      it "leaves the letters of western Europe alone, also in the form that macOS uses" do
        expect(Lettering.printable("Für Élise – 2½")).to eq("Für Élise – 2½")
        expect(Lettering.printable("Größe".unicode_normalize(:nfd))).to eq("Größe")
      end

      it "spells Cyrillic in Latin letters" do
        expect(Lettering.printable("Сергей Рахманинов")).to eq("Sergey Rakhmaninov")
      end

      it "drops the accents that the fonts lack" do
        expect(Lettering.printable("Dvořák, Łódź")).to eq("Dvorák, Lódz")
      end

      it "leaves out what it can't spell, and the dash before it" do
        expect(Lettering.printable("Рахманинов – 夜")).to eq("Rakhmaninov")
        expect(Lettering.printable("夜")).to eq("")
      end
    end
  end
end
