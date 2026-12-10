# frozen_string_literal: true

require "fileutils"
require_relative "test_helper"
require_relative "../lib/series"

# A series applies its patches in order, and stops at the first whose
# lines the source no longer has, as a new Ruby can move them.
class SeriesTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @line = File.join(@dir, "9.9")
    @source = File.join(@dir, "source")
    FileUtils.mkdir_p([@line, @source])
    File.write(File.join(@source, "a.c"), "one\ntwo\nthree\n")
    patch("first", "-two\n+two and a half\n", " one\n", " three\n")
    patch("second", "-three\n+three, then four\n", " two and a half\n", "")
    File.write(File.join(@line, "series.yml"), "phone:\n  - first\n  - second\ndesk:\n  - second\n")
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_applies_each_patch_in_order
    Series.load(@line, "phone").apply(@source)

    assert_equal "one\ntwo and a half\nthree, then four\n", File.read(File.join(@source, "a.c"))
  end

  def test_stops_at_a_patch_whose_lines_the_source_has_not
    error = assert_raises(Series::Failure) { Series.load(@line, "desk").apply(@source) }

    assert_match(/\Asecond\.patch does not apply to /, error.message)
    assert_equal "one\ntwo\nthree\n", File.read(File.join(@source, "a.c"))
  end

  def test_a_platform_with_no_series_is_refused
    error = assert_raises(Series::Failure) { Series.load(@line, "watch") }

    assert_equal "9.9 has no series for watch", error.message
  end

  # Writes the patch +name+ of a.c, changing +change+ between +before+
  # and +after+, its context.
  private def patch(name, change, before, after)
    old_lines = (before + change + after).lines.grep_v(/\A\+/).size
    new_lines = (before + change + after).lines.grep_v(/\A-/).size
    start = (name == "first") ? 1 : 2
    File.write(File.join(@line, "#{name}.patch"),
      "Subject: #{name}\n\n---\n--- a/a.c\n+++ b/a.c\n@@ -#{start},#{old_lines} +#{start},#{new_lines} @@\n#{before}#{change}#{after}")
  end
end
