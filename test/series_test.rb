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

  def test_copies_only_the_files_its_patches_change
    File.write(File.join(@source, "unrelated.c"), "left alone\n")
    FileUtils.mkdir_p(File.join(@source, "ext"))
    File.write(File.join(@source, "ext", "b.c"), "four\n")
    File.write(File.join(@line, "deep.patch"), "Subject: deep\n\n---\n--- a/ext/b.c\n+++ b/ext/b.c\n@@ -1 +1 @@\n-four\n+five\n")
    File.write(File.join(@line, "series.yml"), "phone:\n  - first\n  - deep\n")
    copy = File.join(@dir, "copy")

    Series.load(@line, "phone").copy_changed_files(@source, copy)

    assert_equal %w[a.c ext/b.c], Dir.glob("**/*", base: copy).select { |path| File.file?(File.join(copy, path)) }.sort
    assert_equal File.read(File.join(@source, "a.c")), File.read(File.join(copy, "a.c"))
  end

  def test_a_copy_takes_the_series_whole_where_the_source_would
    copy = File.join(@dir, "copy")
    File.write(File.join(@source, "unrelated.c"), "left alone\n")

    series = Series.load(@line, "phone")
    series.copy_changed_files(@source, copy)
    series.apply(copy)

    assert_equal "one\ntwo and a half\nthree, then four\n", File.read(File.join(copy, "a.c"))
    assert_equal "one\ntwo\nthree\n", File.read(File.join(@source, "a.c"))
  end

  def test_a_copy_has_no_file_the_source_lacks_and_the_series_then_stops_at_it
    File.delete(File.join(@source, "a.c"))
    copy = File.join(@dir, "copy")
    series = Series.load(@line, "phone")

    series.copy_changed_files(@source, copy)
    error = assert_raises(Series::Failure) { series.apply(copy) }

    assert_match(/\Afirst\.patch does not apply to /, error.message)
  end

  def test_a_copy_takes_a_file_a_patch_makes_only_if_the_source_has_it
    File.write(File.join(@line, "make.patch"), "Subject: make\n\n---\n--- /dev/null\n+++ b/new.c\n@@ -0,0 +1 @@\n+new\n")
    File.write(File.join(@line, "series.yml"), "phone:\n  - make\n")
    File.write(File.join(@source, "new.c"), "already\n")
    copy = File.join(@dir, "copy")
    series = Series.load(@line, "phone")

    series.copy_changed_files(@source, copy)

    assert_equal "already\n", File.read(File.join(copy, "new.c"))
    assert_raises(Series::Failure) { series.apply(copy) }
  end

  def test_a_copy_refuses_a_path_outside_the_folder_it_copies_to
    File.write(File.join(@line, "out.patch"), "Subject: out\n\n---\n--- a/../out.c\n+++ b/../out.c\n@@ -1 +1 @@\n-a\n+b\n")
    File.write(File.join(@line, "series.yml"), "phone:\n  - out\n")
    copy = File.join(@dir, "copy")

    error = assert_raises(Series::Failure) { Series.load(@line, "phone").copy_changed_files(@source, copy) }

    assert_match(/\Aa patch changes \.\.\/out\.c, outside /, error.message)
  end

  # A platform can take none of a line's patches, as iOS takes none of
  # OpenSSL's.
  def test_a_series_of_no_patches_copies_no_file_and_changes_none
    File.write(File.join(@line, "series.yml"), "phone: []\n")
    copy = File.join(@dir, "copy")
    series = Series.load(@line, "phone")

    series.copy_changed_files(@source, copy)
    series.apply(copy)

    assert_empty Dir.children(copy)
  end

  def test_a_copy_of_a_missing_patch_is_refused
    File.write(File.join(@line, "series.yml"), "phone:\n  - gone\n")

    error = assert_raises(Series::Failure) { Series.load(@line, "phone").copy_changed_files(@source, File.join(@dir, "copy")) }

    assert_match(/gone\.patch/, error.message)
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
