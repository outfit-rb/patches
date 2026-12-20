# frozen_string_literal: true

require "fileutils"
require "yaml"
require_relative "test_helper"
require_relative "../lib/ruby_releases"
require_relative "../lib/source_pin"

# The record of the release of Ruby that a line's series are proven to
# apply to, in the line's source.yml.
class SourcePinTest < Minitest::Test
  RECORD = <<~YAML
    # The release of Ruby each series of this folder is proven to apply to.
    # A second line of its header.
    revision: 30054fe83a
    url: https://cache.ruby-lang.org/pub/ruby/4.1/ruby-4.1.0-preview2.tar.gz
    sha256: 1a7e6b5f74dd41f4ead4b7a5834a7bd824dbb9dccc44c209a94d890872eece4c
  YAML

  def setup
    @dir = Dir.mktmpdir
    @path = File.join(@dir, "source.yml")
    File.write(@path, RECORD)
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_version_is_the_one_in_the_name_of_the_tarball
    assert_equal "4.1.0-preview2", SourcePin.new(@path).version
  end

  def test_version_refuses_a_url_that_is_not_a_tarball_of_ruby
    File.write(@path, RECORD.sub("ruby-4.1.0-preview2.tar.gz", "snapshot.tar.gz"))

    error = assert_raises(SourcePin::Error) { SourcePin.new(@path).version }

    assert_equal "#{@path} pins a url that is no tarball of a release of Ruby: " \
                 "https://cache.ruby-lang.org/pub/ruby/4.1/snapshot.tar.gz", error.message
  end

  def test_move_to_pins_the_release_at_its_revision
    SourcePin.new(@path).move_to(release, "abcdef0123")

    assert_equal({ "revision" => "abcdef0123", "url" => release.url, "sha256" => release.sha256 }, YAML.safe_load_file(@path))
  end

  def test_move_to_keeps_the_header_of_the_record
    SourcePin.new(@path).move_to(release, "abcdef0123")

    assert_equal RECORD.lines.first(2), File.readlines(@path).first(2)
  end

  def test_move_to_keeps_a_revision_of_digits_a_string
    SourcePin.new(@path).move_to(release, "1234567890")

    assert_equal "1234567890", YAML.safe_load_file(@path).fetch("revision")
  end

  private def release
    RubyReleases::Release.new(version: "4.1.0", url: "https://cache.ruby-lang.org/pub/ruby/4.1/ruby-4.1.0.tar.gz", sha256: "ab" * 32)
  end
end
