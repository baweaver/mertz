# typed: false
# frozen_string_literal: true

require "stringio"

# Runs the mertz command inside of a spec.
module CLIHelpers
  # -> [exit status, what it printed, what it complained about]
  def run(*words)
    out, err, $stdout, $stderr = $stdout, $stderr, StringIO.new, StringIO.new
    status = Mertz::CLI.run(words)
    [status, $stdout.string, $stderr.string]
  ensure
    $stdout, $stderr = out, err
  end

  # Runs mertz in a folder of its own, with a file in it.
  def make(name, contents, *options)
    in_folder do |folder|
      Dir.chdir(folder) do
        File.binwrite(name, contents)
        status, printed, problem = run(name, *options)
        yield(status, printed + problem)
      end
    end
  end

  # Two beats that a guitar can play.
  def guitar = midi_of([[0, 48, 45], [0, 48, 60], [48, 96, 64]])

  # Too low and too wide for a guitar.
  def piano(measures: 2)
    beats = 4 * measures
    right = Array.new(beats) { |index| [index * 48, (index + 1) * 48, 74 + index % 3] }
    chords = Array.new(beats) { |index|
      [52, 55, 60, 64, 67, 72].map { |pitch| [index * 48, index * 48 + 48, pitch] }
    }
    midi_file(right, chords.flatten(1), Array.new(beats / 2) { |half| [half * 96, half * 96 + 96, 28] })
  end
end
