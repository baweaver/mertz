# frozen_string_literal: true

module Mertz
  RSpec.describe "Signatures" do
    it "aren't checked while Mertz runs, except where a method is abstract" do
      checked = Dir[File.expand_path("../../lib/**/*.rb", __dir__)].flat_map { |path|
        File.readlines(path, encoding: "UTF-8").grep(/^\s*sig\b(?! \{ abstract)/).map { |line|
          "#{path}: #{line.strip}"
        }
      }
      expect(checked).to(eq([]))
    end
  end
end
