# typed: strict
# frozen_string_literal: true

require "open3"

module Mertz
  module Common
    # Finds and runs other programs, for what Ruby has no library for.
    module Programs
      extend T::Sig

      # The path of a program, or nil if it isn't installed. name may be a path already.
      T::Sig::WithoutRuntime.sig { params(name: String).returns(T.nilable(String)) }
      def self.find(name)
        return (name if File.executable?(name)) if name.include?(File::SEPARATOR)

        folders = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR)
        paths = folders.map { |folder| File.join(folder, name) }
        paths.find { |path| File.file?(path) && File.executable?(path) }
      end

      # Runs a program and returns what it printed. purpose says what it was for, such
      # as "read the recording".
      T::Sig::WithoutRuntime.sig { params(name: String, arguments: T::Array[String], purpose: String).returns(String) }
      def self.run(name, arguments, purpose:)
        program = find(name)
        unless program
          raise Error, "Install #{name} to #{purpose}."
        end

        output, problem, status = T.unsafe(Open3).capture3(program, *arguments, binmode: true)
        return output if status.success?

        raise Error, "#{File.basename(name)} could not #{purpose}: #{problem.lines.last&.strip}"
      end
    end
  end
end
