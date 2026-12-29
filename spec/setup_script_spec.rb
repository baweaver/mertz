# typed: false
# frozen_string_literal: true

require "open3"

RSpec.describe "bin/setup" do
  let(:script) { File.expand_path("../bin/setup", __dir__) }
  let(:programs) { {"ruby" => "", "gem" => "", "bundle" => "", "rubyfmt" => ""} }

  # -> [what it printed, exit status, what it asked other programs]
  def setup(*words)
    with_programs(programs) do |folder|
      path = [folder, "/usr/bin", "/bin"].join(File::PATH_SEPARATOR)
      printed, status = Open3.capture2e({"PATH" => path}, script, *words, stdin_data: "")
      [printed, status.exitstatus, asked(folder)]
    end
  end

  it "installs the gem from the folder, and then what Mertz can use" do
    printed, status, asked = setup
    expect(status).to(eq(0))
    expect(asked.map { |line| line[/\A\S+ \S+/] }).to(eq(["ruby -e", "gem build", "gem install", "ruby -Ilib"]))
    expect(asked.last).to(eq("ruby -Ilib exe/mertz setup"))
    expect(printed).to(include("Try it:"))
  end

  it "adds the gems, the hooks and rubyfmt for a contributor" do
    _, status, asked = setup("--dev", "--yes")
    expect(status).to(eq(0))
    expect(asked).to(include("bundle install", "bundle exec rake hooks", "ruby -Ilib exe/mertz setup --yes"))
  end

  it "stops when Ruby is too old" do
    programs["ruby"] = "case \"$1\" in --version) echo 'ruby 3.4' ;; *) exit 1 ;; esac"
    printed, status, asked = setup("--dev")
    expect(status).to(eq(1))
    expect(printed).to(include("Mertz needs Ruby 4.0 or later, and this is ruby 3.4."))
    expect(asked.grep(/\A(gem|bundle)/)).to(be_empty)
  end

  it "goes on, and says so in its status, when something is missing at the end" do
    programs["ruby"] = "case \"$1\" in -Ilib) exit 1 ;; esac"
    programs["bundle"] = "exit 1"
    printed, status, = setup("--dev")
    expect([status, printed]).to(match([1, /Try it:/]))
  end

  it "says no to a word that it doesn't know" do
    expect(setup("--all")).to(match([/--dev and --yes, not --all/, 1, []]))
  end

  context("without rubyfmt") do
    before { programs.delete("rubyfmt") }

    it "says where to get it if there is no Homebrew" do
      printed, status, = setup("--dev", "--yes")
      expect([status, printed]).to(match([1, %r{Get it from https://}]))
    end

    it "asks Homebrew for it only after a yes" do
      programs["brew"] = ""
      printed, status, asked = setup("--dev")
      expect([status, printed]).to(match([1, /brew install rubyfmt/]))
      expect(asked.grep(/brew/)).to(be_empty)
      expect(setup("--dev", "--yes").last).to(include("brew install rubyfmt"))
    end
  end
end
