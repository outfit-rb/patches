# frozen_string_literal: true

require "fileutils"
require "yaml"
require_relative "support/origin"
require_relative "support/server"
require_relative "test_helper"
require_relative "../lib/release_watch"

# Moves each line's source.yml to Ruby's newest release of the line.
class ReleaseWatchTest < Minitest::Test
  PREVIEW2 = "ab" * 32
  RELEASE = "cd" * 32

  def setup
    @dir = Dir.mktmpdir
    @root = File.join(@dir, "patches")
    @origin = File.join(@dir, "origin")
    @commit = Origin.commit(@origin, "release", "version.h" => "4.1.0\n")
    Origin.git(@origin, "tag", "v4.1.0")
    @server = Server.new(%w[4.0.0 4.1.0-preview2 4.1.0 4.1.1 4.2.0].to_h { |version| ["/ruby-#{version}.tar.gz", "a tarball"] }, broken: ["/ruby-4.1.3.tar.gz"])
    pin("4.1", "4.1.0-preview2", PREVIEW2)
  end

  def teardown
    @server.stop
    FileUtils.rm_rf(@dir)
  end

  def test_moves_a_line_to_a_newer_release_of_it
    moves = watch(list("4.1.0-preview2" => PREVIEW2, "4.1.0" => RELEASE))

    assert_equal [["4.1", "4.1.0-preview2", "4.1.0"]], moves
    assert_equal({ "revision" => @commit[0, 10], "url" => url("4.1.0"), "sha256" => RELEASE }, YAML.safe_load_file(File.join(@root, "4.1", "source.yml")))
  end

  def test_moves_nothing_when_the_pin_is_the_newest_release
    before = File.read(File.join(@root, "4.1", "source.yml"))

    assert_empty watch(list("4.1.0-preview2" => PREVIEW2), repository: File.join(@dir, "gone"))
    assert_equal before, File.read(File.join(@root, "4.1", "source.yml"))
  end

  def test_moves_nothing_when_the_list_has_only_older_releases_than_the_pin
    pin("4.1", "4.1.0", RELEASE)

    assert_empty watch(list("4.1.0-preview2" => PREVIEW2, "4.1.0" => RELEASE), repository: File.join(@dir, "gone"))
  end

  def test_moves_nothing_for_a_line_whose_releases_the_list_lacks
    assert_empty watch(list("4.0.0" => RELEASE), repository: File.join(@dir, "gone"))
  end

  def test_moves_each_line_by_itself_and_leaves_the_folders_without_a_source_yml
    pin("4.0", "4.0.0-preview3", PREVIEW2)
    FileUtils.mkdir_p(File.join(@root, "4.2"))
    Origin.git(@origin, "tag", "v4.0.0")

    moves = watch(list("4.1.0-preview2" => PREVIEW2, "4.0.0" => RELEASE, "4.2.0" => RELEASE))

    assert_equal [["4.0", "4.0.0-preview3", "4.0.0"]], moves
    refute_path_exists File.join(@root, "4.2", "source.yml")
  end

  def test_leaves_the_pins_of_openssl_alone
    FileUtils.mkdir_p(File.join(@root, "openssl", "3.5"))
    File.write(File.join(@root, "openssl", "3.5", "source.yml"), "version: 3.5.0\n")

    watch(list("4.1.0-preview2" => PREVIEW2))

    assert_equal "version: 3.5.0\n", File.read(File.join(@root, "openssl", "3.5", "source.yml"))
  end

  def test_moves_nothing_when_ruby_has_no_tag_for_the_release
    error = assert_raises(RubyTag::Error) { watch(list("4.1.0-preview2" => PREVIEW2, "4.1.1" => RELEASE)) }

    assert_equal "#{@origin} has no tag v4.1.1", error.message
    assert_equal "4.1.0-preview2", SourcePin.new(File.join(@root, "4.1", "source.yml")).version
  end

  # Ruby can list a release before its tarball can be downloaded.
  def test_a_release_whose_tarball_cannot_be_downloaded_yet_is_on_its_way_and_moves_nothing
    moves = nil
    _, said = capture_io { moves = ReleaseWatch.move(@root, RubyReleases.parse(list("4.1.0-preview2" => PREVIEW2, "4.1.2" => RELEASE)), repository: File.join(@dir, "gone")) }

    assert_empty moves
    assert_includes said, "Ruby 4.1.2 is on its way: Ruby lists it, and its tarball can't be downloaded yet\n"
    assert_equal "4.1.0-preview2", SourcePin.new(File.join(@root, "4.1", "source.yml")).version
  end

  def test_a_release_listed_with_no_tarball_is_on_its_way
    assert_empty watch("- version: 4.1.0\n", repository: File.join(@dir, "gone"))
  end

  def test_a_line_moves_to_the_newest_release_that_is_out_while_a_newer_one_is_on_its_way
    moves = watch(list("4.1.2" => RELEASE, "4.1.0" => RELEASE, "4.1.0-preview2" => PREVIEW2))

    assert_equal [["4.1", "4.1.0-preview2", "4.1.0"]], moves
  end

  def test_moves_nothing_when_the_server_cannot_say_whether_the_release_is_out
    error = assert_raises(Download::Error) { watch(list("4.1.3" => RELEASE, "4.1.0" => RELEASE)) }

    assert_equal "#{url('4.1.3')} answered 503", error.message
    assert_equal "4.1.0-preview2", SourcePin.new(File.join(@root, "4.1", "source.yml")).version
  end

  def test_moves_nothing_to_a_release_whose_tarball_the_list_has_no_sha256_for
    error = assert_raises(RubyReleases::Error) { watch(list("4.1.0" => nil)) }

    assert_equal "Ruby lists no SHA-256 for the tarball of 4.1.0", error.message
    assert_equal "4.1.0-preview2", SourcePin.new(File.join(@root, "4.1", "source.yml")).version
  end

  private def watch(list, repository: @origin)
    capture_io { return ReleaseWatch.move(@root, RubyReleases.parse(list), repository:) }
  end

  private def list(releases)
    YAML.dump(releases.map { |version, sha256| { "version" => version, "url" => { "gz" => url(version) }, "sha256" => { "gz" => sha256 }.compact } })
  end

  private def url(version) = @server.url("/ruby-#{version}.tar.gz")

  private def pin(line, version, sha256)
    FileUtils.mkdir_p(File.join(@root, line))
    File.write(File.join(@root, line, "source.yml"), "# Header.\nrevision: 0000000000\nurl: #{url(version)}\nsha256: #{sha256}\n")
  end
end
