# frozen_string_literal: true

require "fileutils"
require "open3"
require "rbconfig"
require "yaml"
require_relative "support/origin"
require_relative "support/server"
require_relative "test_helper"

# bin/move-releases, run as a program in a copy of the repository's code
# beside a line of patches, with a list of releases, a server of tarballs,
# and a repository of tags made here in place of Ruby's.
class MoveReleasesTest < Minitest::Test
  PREVIEW2 = "ab" * 32
  RELEASE = "cd" * 32

  def setup
    @dir = Dir.mktmpdir
    @server = Server.new({ "/ruby-4.1.0.tar.gz" => "a tarball", "/ruby-4.1.1.tar.gz" => "a tarball" })
    @root = File.join(@dir, "patches")
    FileUtils.mkdir_p(File.join(@root, "bin"))
    FileUtils.cp(File.join(Patch::ROOT, "bin", "move-releases"), File.join(@root, "bin"))
    FileUtils.cp_r(File.join(Patch::ROOT, "lib"), @root)
    FileUtils.mkdir_p(File.join(@root, "4.1"))
    File.write(File.join(@root, "4.1", "source.yml"), "# Header.\nrevision: 0000000000\nurl: #{url('4.1.0-preview2')}\nsha256: #{PREVIEW2}\n")
    @origin = File.join(@dir, "origin")
    @commit = Origin.commit(@origin, "release", "version.h" => "4.1.0\n")
    Origin.git(@origin, "tag", "v4.1.0")
  end

  def teardown
    @server.stop
    FileUtils.rm_rf(@dir)
  end

  def test_prints_each_move_and_pins_the_release
    out, error, status = move("4.1.0-preview2" => PREVIEW2, "4.1.0" => RELEASE)

    assert status.success?, error
    assert_equal "4.1: 4.1.0-preview2 -> 4.1.0\n", out
    assert_equal [@commit[0, 10], url("4.1.0"), RELEASE], YAML.safe_load_file(File.join(@root, "4.1", "source.yml")).values
  end

  def test_prints_nothing_when_no_line_has_a_newer_release
    out, error, status = move("4.1.0-preview2" => PREVIEW2)

    assert status.success?, error
    assert_empty out
  end

  def test_fails_with_the_reason_when_a_release_has_no_tag
    out, error, status = move("4.1.0-preview2" => PREVIEW2, "4.1.1" => RELEASE)

    refute status.success?
    assert_empty out
    assert_includes error, "bin/move-releases: #{@origin} has no tag v4.1.1"
  end

  def test_says_a_release_is_on_its_way_and_succeeds
    out, error, status = move("4.1.0-preview2" => PREVIEW2, "4.1.2" => RELEASE)

    assert status.success?, error
    assert_empty out
    assert_includes error, "Ruby 4.1.2 is on its way: Ruby lists it, and its tarball can't be downloaded yet"
  end

  private def move(releases)
    list = File.join(@dir, "releases.yml")
    File.write(list, YAML.dump(releases.map { |version, sha256| { "version" => version, "url" => { "gz" => url(version) }, "sha256" => { "gz" => sha256 } } }))
    Open3.capture3(RbConfig.ruby, File.join(@root, "bin", "move-releases"), "--releases", list, "--tags-from", @origin)
  end

  private def url(version) = @server.url("/ruby-#{version}.tar.gz")
end
