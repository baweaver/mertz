# typed: strict
# frozen_string_literal: true

require "tmpdir"

module Mertz
  module Scanning
    # A page of printed music as a gray picture.
    class Page < T::Struct
      extend T::Sig

      PICTURES = T.let(%w[.png .jpg .jpeg .tif .tiff .webp].freeze, T::Array[String])
      PDF = ".pdf"

      # Dots per inch to draw a PDF with. More shows nothing that the models use.
      DENSITY = 300

      # How a gray picture without any packing begins, with its width and height.
      HEADER = T.let(/\AP5\s+(\d+)\s+(\d+)\s+\d+\s/n, Regexp)
      HEADER_BYTES = 64
      WHITE = 255.0

      # The first model halves a page five times.
      MULTIPLE = 32

      const :path, String
      const :width, Integer
      const :height, Integer

      class << self
        extend T::Sig

        # Yields the pages of a file, which are gone afterwards. numbers are the pages to take of a PDF, or nil for all.
        T::Sig::WithoutRuntime.sig do
          type_parameters(:Result)
            .params(
              name: String,
              numbers: T.nilable(T::Range[Integer]),
              _blk: T.proc.params(pages: T::Array[Page]).returns(T.type_parameter(:Result))
            )
            .returns(T.type_parameter(:Result))
        end
        def open(name, numbers: nil, &_blk)
          Dir.mktmpdir("mertz-pages") do |folder|
            File.extname(name).downcase == PDF ? draw(name, folder:, numbers:) : copy(name, folder:)
            pages = Dir[File.join(folder, "*.pgm")].sort.map { |path| at(path) }
            raise Error, "#{name} has no such pages" if pages.empty?

            yield(pages)
          end
        end

        private

        T::Sig::WithoutRuntime.sig { params(name: String, folder: String, numbers: T.nilable(T::Range[Integer])).void }
        def draw(name, folder:, numbers:)
          wanted = numbers ? ["-f", numbers.min.to_s, "-l", numbers.max.to_s] : []
          arguments = ["-gray", "-r", DENSITY.to_s, *wanted, name, File.join(folder, "page")]
          Common::Programs.run("pdftoppm", arguments, purpose: "read the PDF")
        end

        T::Sig::WithoutRuntime.sig { params(name: String, folder: String).void }
        def copy(name, folder:)
          arguments = ["-v", "error", "-i", name, "-frames:v", "1", "-pix_fmt", "gray", File.join(folder, "page.pgm")]
          Common::Programs.run("ffmpeg", arguments, purpose: "read the picture")
        end

        T::Sig::WithoutRuntime.sig { params(path: String).returns(Page) }
        def at(path)
          size = File.binread(path, HEADER_BYTES).to_s.match(HEADER) or raise(Error, "The picture can't be read")
          new(path:, width: size[1].to_i, height: size[2].to_i)
        end
      end

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def longest = [width, height].max

      # The page with its longer side that many pixels, and white at the right and at the bottom to fill it up. A row for
      # each line, from 0 for black to 1 for white.
      T::Sig::WithoutRuntime.sig { params(length: Integer).returns(T::Array[T::Array[Float]]) }
      def pixels(length)
        columns, rows = scaled(width, length:), scaled(height, length:)
        filter = "scale=#{columns}:#{rows}:flags=lanczos,pad=#{filled(columns)}:#{filled(rows)}:0:0:white,format=gray"
        arguments = ["-v", "error", "-i", path, "-vf", filter, "-f", "rawvideo", "-"]
        gray = Common::Programs.run("ffmpeg", arguments, purpose: "read the picture")
        gray.bytes.each_slice(filled(columns)).map { |line| line.map { |byte| byte / WHITE } }
      end

      private

      T::Sig::WithoutRuntime.sig { params(side: Integer, length: Integer).returns(Integer) }
      def scaled(side, length:) = [MULTIPLE, (side * length.fdiv(longest)).round].max

      T::Sig::WithoutRuntime.sig { params(side: Integer).returns(Integer) }
      def filled(side) = (side.fdiv(MULTIPLE)).ceil * MULTIPLE
    end
  end
end
