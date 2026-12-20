# frozen_string_literal: true

require "fileutils"
require "yaml"
require_relative "support/origin"
require_relative "test_helper"
require_relative "../lib/release_watch"

# Moves each line's source.yml to Ruby's newest release of the line.
class ReleaseWatchTest < Minitest::Test
  HEADER = "name\turl\tsha1\tsha256\tsha512\n"
  PREVIEW2 = "ab" * 32
  RELEASE = "cd" * 32

  def setup
    @dir = Dir.mktmpdir
    @root = File.join(@dir, "patches")
    @origin = File.join(@dir, "origin")
    @commit = Origin.commit(@origin, "release", "version.h" => "4.1.0\n")
    Origin.git(@origin, "tag", "v4.1.0")
    pin("4.1", "4.1.0-preview2", PREVIEW2)
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_moves_a_line_to_a_newer_release_of_it
    moves = watch(index("4.1.0-preview2" => PREVIEW2, "4.1.0" => RELEASE))

    assert_equal [["4.1", "4.1.0-preview2", "4.1.0"]], moves
    assert_equal({ "revision" => @commit[0, 10], "url" => url("4.1.0"), "sha256" => RELEASE }, YAML.safe_load_file(File.join(@root, "4.1", "source.yml")))
  end

  def test_moves_nothing_when_the_pin_is_the_newest_release
    before = File.read(File.join(@root, "4.1", "source.yml"))

    assert_empty watch(index("4.1.0-preview2" => PREVIEW2), repository: File.join(@dir, "gone"))
    assert_equal before, File.read(File.join(@root, "4.1", "source.yml"))
  end

  def test_moves_nothing_when_the_index_lists_only_older_releases_than_the_pin
    pin("4.1", "4.1.0", RELEASE)

    assert_empty watch(index("4.1.0-preview2" => PREVIEW2, "4.1.0" => RELEASE), repository: File.join(@dir, "gone"))
  end

  def test_moves_nothing_for_a_line_whose_releases_the_index_lacks
    assert_empty watch(index("4.0.0" => RELEASE), repository: File.join(@dir, "gone"))
  end

  def test_moves_each_line_by_itself_and_leaves_the_folders_without_a_source_yml
    pin("4.0", "4.0.0-preview3", PREVIEW2)
    FileUtils.mkdir_p(File.join(@root, "4.2"))
    Origin.git(@origin, "tag", "v4.0.0")

    moves = watch(index("4.1.0-preview2" => PREVIEW2, "4.0.0" => RELEASE, "4.2.0" => RELEASE))

    assert_equal [["4.0", "4.0.0-preview3", "4.0.0"]], moves
    refute_path_exists File.join(@root, "4.2", "source.yml")
  end

  def test_leaves_the_pins_of_openssl_alone
    FileUtils.mkdir_p(File.join(@root, "openssl", "3.5"))
    File.write(File.join(@root, "openssl", "3.5", "source.yml"), "version: 3.5.0\n")

    watch(index("4.1.0-preview2" => PREVIEW2))

    assert_equal "version: 3.5.0\n", File.read(File.join(@root, "openssl", "3.5", "source.yml"))
  end

  def test_moves_nothing_when_ruby_has_no_tag_for_the_release
    error = assert_raises(RubyTag::Error) { watch(index("4.1.0-preview2" => PREVIEW2, "4.1.1" => RELEASE)) }

    assert_equal "#{@origin} has no tag v4.1.1", error.message
    assert_equal "4.1.0-preview2", SourcePin.new(File.join(@root, "4.1", "source.yml")).version
  end

  private def watch(index, repository: @origin)
    capture_io { return ReleaseWatch.move(@root, RubyReleases.parse(index), repository:) }
  end

  private def index(releases)
    HEADER + releases.map { |version, sha256| "ruby-#{version}\t#{url(version)}\t#{'1' * 40}\t#{sha256}\t#{'2' * 128}\n" }.join
  end

  private def url(version) = "https://cache.ruby-lang.org/pub/ruby/#{version[/\A\d+\.\d+/]}/ruby-#{version}.tar.gz"

  private def pin(line, version, sha256)
    FileUtils.mkdir_p(File.join(@root, line))
    File.write(File.join(@root, line, "source.yml"), "# Header.\nrevision: 0000000000\nurl: #{url(version)}\nsha256: #{sha256}\n")
  end
end
