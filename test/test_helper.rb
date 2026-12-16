# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "support/patch"

# Compiles C that a patch makes or adds into an extension of the Ruby
# running the tests, with mkmf, and runs Ruby scripts against it, so
# that a test shows what the patched C does on this computer.
module CompiledC
  # Compiles +source+ as the extension +name+, and returns what +script+
  # prints, formatted with +extension+, the extension's path. The script
  # is a file, so that it can start itself again as a program.
  def compile_and_run(name, source, script)
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "#{name}.c"), source)
      sh(dir, RbConfig.ruby, "-rmkmf", "-e", "create_makefile(#{name.dump})")
      sh(dir, "make")
      File.write(File.join(dir, "script.rb"), format(script, extension: File.join(dir, name).dump))
      sh(dir, RbConfig.ruby, "script.rb")
    end
  end

  private def sh(dir, *command)
    out, status = Open3.capture2e(*command, chdir: dir)
    assert status.success?, "#{command.join(' ')} failed:\n#{out}"
    out
  end
end
