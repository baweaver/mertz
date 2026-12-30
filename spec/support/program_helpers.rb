# typed: false
# frozen_string_literal: true

# Programs that do nothing but write down what they were asked.
module ProgramHelpers
  # Runs the block in a folder that is the whole PATH. programs are names => what each does, as a shell script. The
  # file "asked" in it has a line for every call.
  def with_programs(programs)
    in_folder do |folder|
      programs.each { |name, script| add_program(folder, name, script) }
      before = ENV.fetch("PATH")
      ENV["PATH"] = folder
      yield(folder)
    ensure
      ENV["PATH"] = before
    end
  end

  # The last word is what to install, and then it is there. Poppler is a package with pdftoppm in it.
  def installs(folder = "$(dirname \"$0\")")
    "PATH=/usr/bin:/bin; for last; do :; done; name=\"${last%-free}\"; case \"$name\" in poppler*) name=pdftoppm ;; esac; cp \"$0\" \"#{folder}/$name\""
  end

  def add_program(folder, name, script = "")
    path = File.join(folder, name)
    File.write(path, "#!/bin/sh\necho \"#{name} $*\" >> \"#{folder}/asked\"\n#{script}\n")
    File.chmod(0o755, path)
  end

  def asked(folder)
    path = File.join(folder, "asked")
    File.exist?(path) ? File.readlines(path, chomp: true) : []
  end
end
