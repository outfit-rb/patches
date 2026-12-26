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

  # Two lists of the same patches could part without anyone deciding it.
  def test_visionos_takes_the_series_of_ios
    File.write(File.join(@line, "series.yml"), "ios:\n  - first\n")

    assert_equal Series.load(@line, "ios").patches, Series.load(@line, "visionos").patches
  end

  def test_a_line_with_no_series_for_ios_has_none_for_visionos
    error = assert_raises(Series::Failure) { Series.load(@line, "visionos") }

    assert_equal "9.9 has no series for ios, which visionos takes", error.message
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

  # In a subfolder of a repository, git apply skips a patch that has a
  # "diff --git" header, and exits 0. Builds unpack Ruby's source inside
  # a checkout.
  def test_applies_a_patch_with_a_git_header_inside_a_repository
    repository(@dir)

    Series.new([git_patch]).apply(@source)

    assert_equal "uno\ntwo\nthree\n", File.read(File.join(@source, "a.c"))
  end

  def test_applies_to_a_relative_source_inside_a_repository
    repository(@dir)
    patch = git_patch

    Dir.chdir(@dir) { Series.new([patch]).apply("source") }

    assert_equal "uno\ntwo\nthree\n", File.read(File.join(@source, "a.c"))
  end

  def test_applies_to_a_link_to_a_source_inside_a_repository
    repository(@dir)
    Dir.mktmpdir do |elsewhere|
      link = File.join(elsewhere, "linked")
      File.symlink(@source, link)

      Series.new([git_patch]).apply(link)
    end

    assert_equal "uno\ntwo\nthree\n", File.read(File.join(@source, "a.c"))
  end

  # A git hook runs with such variables set, and they name a repository
  # that git then doesn't have to look for.
  def test_applies_in_an_environment_that_names_a_repository
    repository(@dir)
    named = {"GIT_DIR" => File.join(@dir, ".git"), "GIT_WORK_TREE" => @dir}

    with_environment(named) { Series.new([git_patch]).apply(@source) }

    assert_equal "uno\ntwo\nthree\n", File.read(File.join(@source, "a.c"))
  end

  # Git for Windows sets core.autocrlf, which also checks a source out
  # with CRLF, and a user's attributes file can ask for CRLF too. Ruby's
  # source has LF.
  def test_writes_lf_whatever_line_endings_git_is_configured_for
    File.binwrite(File.join(@dir, "crlf"), "* text eol=crlf\n")
    settings = ["autocrlf = true", "attributesFile = #{File.join(@dir, 'crlf')}"]
    settings.product(["\n", "\r\n"]).each do |setting, ending|
      File.binwrite(File.join(@source, "a.c"), "one#{ending}two#{ending}three#{ending}")

      with_git_configuration("[core]\n\t#{setting}\n") { Series.new([git_patch]).apply(@source) }

      assert_equal "uno\ntwo\nthree\n", File.binread(File.join(@source, "a.c")), "with #{setting}, a source with #{ending.inspect}"
    end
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

  # A patch of a.c with the header git diff writes.
  private def git_patch
    File.join(@line, "git.patch").tap do |path|
      File.binwrite(path, "diff --git a/a.c b/a.c\n--- a/a.c\n+++ b/a.c\n@@ -1,2 +1,2 @@\n-one\n+uno\n two\n")
    end
  end

  private def repository(folder)
    out, status = Open3.capture2e({"GIT_DIR" => nil, "GIT_WORK_TREE" => nil}, "git", "init", "--quiet", folder)
    assert status.success?, out
  end

  # Calls the block with +text+ as the whole of the git configuration.
  private def with_git_configuration(text, &)
    path = File.join(@dir, "gitconfig")
    File.binwrite(path, text)
    with_environment({"GIT_CONFIG_GLOBAL" => path, "GIT_CONFIG_NOSYSTEM" => "1"}, &)
  end

  private def with_environment(variables)
    before = variables.to_h { |name, _| [name, ENV[name]] }
    ENV.update(variables)
    yield
  ensure
    ENV.update(before)
  end
end
