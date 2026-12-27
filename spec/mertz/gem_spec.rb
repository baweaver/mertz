# typed: false
# frozen_string_literal: true

RSpec.describe "The gem" do
  root = File.expand_path("../..", __dir__)
  files = Gem::Specification.load(File.join(root, "mertz.gemspec")).files

  files.grep(/\.md\z/).each do |page|
    it "has every file that #{page} links to" do
      links = File.read(File.join(root, page), encoding: "UTF-8").scan(/\]\(([^)#\s]+)/).flatten
      paths = links.grep_v(/\A[a-z]+:/).map { |link| File.join(File.dirname(page), link) }
      missing = paths.map { |path| Pathname(path).cleanpath.to_s }.reject { |path|
        files.any? { |file| file == path || file.start_with?("#{path}/") }
      }
      expect(missing).to(be_empty)
    end
  end
end
