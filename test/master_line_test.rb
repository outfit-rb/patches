# frozen_string_literal: true

require "fileutils"
require "open3"
require "yaml"
require_relative "test_helper"
require_relative "../lib/master_line"

# The folder of the line that Ruby's master is of, made from the newest
# line's patches on the day master first reports a version of a new line.
class MasterLineTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir
    @record = File.join(@root, "tmp", "master.yml")
  end

  def teardown
    FileUtils.rm_rf(@root)
  end

  def test_a_new_line_gets_the_newest_lines_patches_and_series_and_neither_its_release_nor_its_record
    line("4.1", "a.patch" => "a\n", "series.yml" => "linux: [a]\n", "source.yml" => "url: x\n", "master.yml" => "version: 4.1.0-dev\n")
    record("4.2.0-dev")

    assert_equal "4.2", MasterLine.place(@record, root: @root)
    assert_equal %w[a.patch master.yml series.yml], files("4.2")
    assert_equal ["a\n", "linux: [a]\n"], [read("4.2/a.patch"), read("4.2/series.yml")]
  end

  def test_the_record_moves_into_the_new_line_out_of_the_old_one
    line("4.1", "series.yml" => "{}\n", "master.yml" => "version: 4.1.0-dev\n")
    record("4.2.0-dev")

    MasterLine.place(@record, root: @root)

    assert_equal "version: 4.2.0-dev\n", read("4.2/master.yml")
    refute_path_exists File.join(@root, "4.1", "master.yml")
    refute_path_exists @record
  end

  def test_the_newest_line_is_the_one_with_the_greatest_numbers_not_the_greatest_text
    line("4.9", "a.patch" => "nine\n", "series.yml" => "{}\n")
    line("4.10", "a.patch" => "ten\n", "series.yml" => "{}\n")
    line("3.5", "a.patch" => "three\n", "series.yml" => "{}\n")
    record("4.11.0-dev")

    MasterLine.place(@record, root: @root)

    assert_equal "ten\n", read("4.11/a.patch")
  end

  def test_a_line_that_has_a_folder_keeps_it_as_it_is_and_takes_the_record
    line("4.1", "a.patch" => "old\n", "series.yml" => "{}\n", "source.yml" => "url: x\n", "master.yml" => "version: 4.1.0-dev\n")
    line("4.2", "a.patch" => "own\n", "series.yml" => "{}\n")
    record("4.2.0-dev")

    MasterLine.place(@record, root: @root)

    assert_equal ["own\n", "version: 4.2.0-dev\n"], [read("4.2/a.patch"), read("4.2/master.yml")]
    refute_path_exists File.join(@root, "4.1", "master.yml")
  end

  def test_a_folder_of_another_kind_than_a_ruby_line_is_not_a_line_to_copy
    line("openssl/3.5", "series.yml" => "{}\n")
    line("4.1", "a.patch" => "a\n", "series.yml" => "{}\n")
    record("4.2.0-dev")

    MasterLine.place(@record, root: @root)

    assert_equal %w[a.patch master.yml series.yml], files("4.2")
  end

  def test_a_version_of_no_line_raises
    line("4.1", "series.yml" => "{}\n")
    record("nightly")

    error = assert_raises(MasterLine::Error) { MasterLine.place(@record, root: @root) }
    assert_match(/nightly/, error.message)
  end

  def test_a_new_line_with_no_line_to_copy_raises
    record("4.2.0-dev")

    error = assert_raises(MasterLine::Error) { MasterLine.place(@record, root: @root) }
    assert_match(/4\.2/, error.message)
    refute_path_exists File.join(@root, "4.2")
  end

  def test_the_program_fails_with_the_reason_when_the_record_s_version_is_of_no_line
    record("nightly")

    out, status = Open3.capture2e(RbConfig.ruby, File.join(Patch::ROOT, "bin", "place-master-record"), @record)

    refute_predicate status, :success?
    assert_match(/nightly/, out)
    assert_path_exists @record
  end

  private def record(version)
    FileUtils.mkdir_p(File.dirname(@record))
    File.write(@record, "version: #{version}\n")
  end

  private def line(name, contents)
    contents.each do |file, text|
      path = File.join(@root, name, file)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, text)
    end
  end

  private def files(name) = Dir.children(File.join(@root, name)).sort

  private def read(path) = File.read(File.join(@root, path))
end
