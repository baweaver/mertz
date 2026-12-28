# typed: strict
# frozen_string_literal: true

# Writes a text tab, a PDF and an MP3 of every piece in this folder, in tmp/exports.
#
#   ruby corpus/export.rb

Encoding.default_external = Encoding::UTF_8
require "fileutils"

require_relative "piece"

folder = Corpus::EXPORTS
FileUtils.mkdir_p(folder)
Corpus::PIECES.each do |piece|
  tab = piece.kind == "song" && Corpus::SOLOS.key?(piece.name) ? piece.solo : piece.tab
  %w[txt pdf mp3].each do |kind|
    path = File.join(folder, "#{piece.name}.#{kind}")
    Mertz::Tabs::Export.write(tab, path:)
    puts(path)
  end
end
