# frozen_string_literal: true

require "fileutils"
require "rubygems/package"
require "zlib"
require_relative "test_helper"
require_relative "../lib/tarball"

# A gzipped tarball unpacked by tar, whose archive name may hold a colon
# (as a Windows path does after its drive letter), which GNU tar reads
# as the end of a remote host's name unless a slash comes before it.
class TarballTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_unpack_strips_the_top_folder_into_the_destination
    destination = File.join(@dir, "out")
    FileUtils.mkdir_p(destination)

    Tarball.unpack(tarball("ruby.tar.gz"), destination)

    assert_equal "text\n", File.read(File.join(destination, "lib", "file.rb"))
  end

  def test_unpack_reads_a_tarball_whose_name_has_a_colon
    destination = File.join(@dir, "out")
    FileUtils.mkdir_p(destination)

    tarball("host:ruby.tar.gz")
    Dir.chdir(@dir) { Tarball.unpack("host:ruby.tar.gz", destination) }

    assert_equal "text\n", File.read(File.join(destination, "lib", "file.rb"))
  end

  def test_unpack_raises_when_tar_fails
    path = File.join(@dir, "broken.tar.gz")
    File.write(path, "not a tarball")

    error = assert_raises(Tarball::Error) { Tarball.unpack(path, @dir) }

    assert_includes error.message, "broken.tar.gz"
  end

  private def tarball(name)
    path = File.join(@dir, name)
    File.open(path, "wb") do |file|
      Zlib::GzipWriter.wrap(file) do |gzip|
        Gem::Package::TarWriter.new(gzip) do |tar|
          tar.mkdir("ruby-1", 0o755)
          tar.mkdir("ruby-1/lib", 0o755)
          tar.add_file_simple("ruby-1/lib/file.rb", 0o644, 5) { |entry| entry.write("text\n") }
        end
      end
    end
    path
  end
end
