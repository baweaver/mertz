# typed: strict
# frozen_string_literal: true

# Measures how well Mertz does on the pieces in this folder.
#
#   ruby corpus/measure.rb            print a table, compare it with baseline.json
#   ruby corpus/measure.rb --accept   save the result as the new baseline

Encoding.default_external = Encoding::UTF_8
require_relative "measurement"

rows = Corpus::Measurement.all
puts(Corpus::Measurement.headings, rows)
if ARGV == ["--accept"]
  Corpus::Measurement.save_baseline(rows)
  puts("Saved as the baseline.")
  exit
end

earlier = Corpus::Measurement.baseline.to_h { |row| [row.name, row] }
worse = rows.flat_map { |row|
  row.worse_than(earlier.fetch(row.name)).map { |change| "#{row.name}: #{change}" }
}
puts(
  worse.empty? ? "Nothing is worse than the baseline." : worse.map { |change| "worse: #{change}" }
)
exit(worse.empty?)
