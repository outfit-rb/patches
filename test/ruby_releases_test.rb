# frozen_string_literal: true

require_relative "test_helper"
require_relative "../lib/ruby_releases"

# Ruby's releases as cache.ruby-lang.org lists them in index.txt.
class RubyReleasesTest < Minitest::Test
  HEADER = "name\turl\tsha1\tsha256\tsha512\n"

  def test_newest_of_a_line_is_the_release_over_its_rcs_and_previews
    releases = parse(row("4.1.0-preview2"), row("4.1.0"), row("4.1.0-rc1"), row("4.1.0-preview10"))

    assert_equal "4.1.0", releases.newest("4.1").version
  end

  def test_newest_of_a_line_is_a_later_rc_over_an_earlier_preview
    releases = parse(row("4.1.0-preview10"), row("4.1.0-rc1"), row("4.1.0-rc2"), row("4.1.0-preview2"))

    assert_equal "4.1.0-rc2", releases.newest("4.1").version
  end

  def test_newest_of_a_line_is_the_highest_patch_level_by_number_not_by_text
    releases = parse(row("4.1.9"), row("4.1.10"), row("4.1.2"))

    assert_equal "4.1.10", releases.newest("4.1").version
  end

  def test_newest_keeps_to_the_line_asked_for
    releases = parse(row("4.0.0"), row("4.1.0-preview2"), row("4.10.0"), row("3.4.1"))

    assert_equal "4.1.0-preview2", releases.newest("4.1").version
  end

  def test_newest_is_nothing_for_a_line_with_no_release
    assert_nil parse(row("4.0.0")).newest("4.1")
  end

  def test_a_release_carries_the_url_and_sha256_the_index_gives
    release = parse(row("4.1.0", sha256: "ab" * 32)).newest("4.1")

    assert_equal ["https://cache.ruby-lang.org/pub/ruby/4.1/ruby-4.1.0.tar.gz", "ab" * 32], [release.url, release.sha256]
  end

  def test_other_archives_and_other_kinds_of_version_are_not_releases
    index = HEADER + row("4.1.0", extension: "tar.xz") + row("4.1.0", extension: "zip") + "ruby-4.1.1-p5\thttps://x/ruby-4.1.1-p5.tar.gz\ta\tb\tc\n" + "ruby-snapshot\thttps://x/snapshot.tar.gz\ta\tb\tc\n"

    assert_nil RubyReleases.parse(index).newest("4.1")
  end

  def test_order_puts_preview_before_rc_before_release
    assert_equal [-1, -1], [%w[4.1.0-preview2 4.1.0-rc1], %w[4.1.0-rc1 4.1.0]].map { |older, newer| RubyReleases.order(older) <=> RubyReleases.order(newer) }
  end

  def test_order_refuses_a_version_that_is_not_a_release_of_ruby
    error = assert_raises(RubyReleases::Error) { RubyReleases.order("4.1") }

    assert_equal 'no order for the Ruby version "4.1"', error.message
  end

  private def parse(*rows) = RubyReleases.parse(HEADER + rows.join)

  private def row(version, sha256: "0" * 64, extension: "tar.gz")
    line = version[/\A\d+\.\d+/]
    "ruby-#{version}\thttps://cache.ruby-lang.org/pub/ruby/#{line}/ruby-#{version}.#{extension}\t#{'1' * 40}\t#{sha256}\t#{'2' * 128}\n"
  end
end
