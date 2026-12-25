# frozen_string_literal: true

require_relative "test_helper"
require_relative "../lib/ruby_releases"

# Ruby's releases as the list its website is made from has them.
class RubyReleasesTest < Minitest::Test
  def test_newer_puts_the_release_before_its_rcs_and_previews
    releases = parse("4.1.0-preview2", "4.1.0", "4.1.0-rc1", "4.1.0-preview10", "4.1.0-rc2", "4.1.0-preview1")

    assert_equal %w[4.1.0 4.1.0-rc2 4.1.0-rc1 4.1.0-preview10 4.1.0-preview2], versions(releases.newer("4.1", "4.1.0-preview1"))
  end

  def test_newer_orders_patch_levels_by_number_not_by_text
    assert_equal %w[4.1.10 4.1.9], versions(parse("4.1.9", "4.1.10", "4.1.2").newer("4.1", "4.1.2"))
  end

  def test_newer_keeps_to_the_line_asked_for
    assert_equal ["4.1.0-preview2"], versions(parse("4.0.0", "4.1.0-preview2", "4.10.0", "4.2.0", "3.4.1").newer("4.1", "4.1.0-preview1"))
  end

  def test_nothing_is_newer_than_the_newest_release_or_in_a_line_with_no_release
    assert_empty parse("4.1.0-preview2", "4.1.0").newer("4.1", "4.1.0")
    assert_empty parse("4.0.0").newer("4.1", "4.1.0-preview1")
  end

  def test_a_release_carries_the_url_and_sha256_the_list_has_for_its_tar_gz
    release = RubyReleases.parse(<<~YAML).newer("4.1", "4.1.0-preview2").first
      # 4.1 series

      - version: 4.1.0
        date: 2026-12-25
        url:
          zip: https://cache.ruby-lang.org/pub/ruby/4.1/ruby-4.1.0.zip
          gz:  https://cache.ruby-lang.org/pub/ruby/4.1/ruby-4.1.0.tar.gz
        sha256:
          zip: #{'cd' * 32}
          gz:  #{'ab' * 32}
    YAML

    assert_equal ["https://cache.ruby-lang.org/pub/ruby/4.1/ruby-4.1.0.tar.gz", "ab" * 32], [release.url, release.sha256]
  end

  # The older entries of the list have no SHA-256, and Ruby 1.8 to 2.0 had
  # patch levels.
  def test_a_patch_level_is_no_release_and_an_entry_may_lack_what_it_has_no_value_for
    release = RubyReleases.parse("- version: 2.0.0-p648\n- version: 2.0.1\n").newer("2.0", "2.0.0").first

    assert_equal ["2.0.1", nil, nil], [release.version, release.url, release.sha256]
  end

  def test_parse_refuses_a_text_that_is_no_list
    ["<html>rate limited</html>", "- version: [4.1.0"].each do |text|
      assert_match(/\Athe list of Ruby's releases can't be read/, assert_raises(RubyReleases::Error) { RubyReleases.parse(text) }.message)
    end
  end

  def test_order_puts_preview_before_rc_before_release
    assert_equal [-1, -1], [%w[4.1.0-preview2 4.1.0-rc1], %w[4.1.0-rc1 4.1.0]].map { |older, newer| RubyReleases.order(older) <=> RubyReleases.order(newer) }
  end

  def test_order_refuses_a_version_that_is_not_a_release_of_ruby
    error = assert_raises(RubyReleases::Error) { RubyReleases.order("4.1") }

    assert_equal 'no order for the Ruby version "4.1"', error.message
  end

  private def parse(*versions) = RubyReleases.parse(YAML.dump(versions.map { |version| { "version" => version } }))

  private def versions(releases) = releases.map(&:version)
end
