# frozen_string_literal: true

require "yaml"
require_relative "test_helper"

# What every line of patches holds: patches that each say why and where,
# and a series for each platform that names only patches there are, and
# takes every patch whose header names that platform; and the one line
# of Ruby's that Ruby's master is of, which records a commit of master too,
# and which alone may have no release pinned, while no release of it exists.
class PatchesTest < Minitest::Test
  # Each line, by its folder under the root: Ruby's, such as 4.1, and
  # OpenSSL's, such as openssl/3.5.
  LINES = Dir.glob(["[0-9]*.[0-9]*", "openssl/[0-9]*.[0-9]*"], base: Patch::ROOT).select { |line| File.directory?(File.join(Patch::ROOT, line)) }.sort

  RUBY_LINES = LINES.grep(/\A[^\/]+\z/)

  def test_there_is_a_line_of_ruby_s_patches
    refute_empty RUBY_LINES
  end

  def test_each_patch_says_why_where_and_from_what_sources_before_its_diff
    each_patch do |name, text|
      header = text[/\A(.*?)^---\n/m, 1] or flunk "#{name} has no --- line before its diff"
      assert_match(/\ASubject: \S.*\n\n\S/, header, "#{name} begins with no subject and reason")
      assert_match(/^Platforms: \S/, header, "#{name} names no platform")
      assert_match(/^Sources:\n- \S/, header, "#{name} cites no source")
      assert_match(/^--- (a\/|\/dev\/null)/, text, "#{name} has no diff")
    end
  end

  def test_each_series_takes_the_patches_whose_headers_name_its_platform_and_no_other
    LINES.each do |line|
      folder = File.join(Patch::ROOT, line)
      series = YAML.safe_load_file(File.join(folder, "series.yml"))
      named = Dir.glob("*.patch", base: folder).to_h do |file|
        [File.basename(file, ".patch"), File.read(File.join(folder, file))[/^Platforms: (.*)$/, 1].split(", ")]
      end
      series.each do |platform, patches|
        assert_empty patches - named.keys, "#{platform}'s series names patches #{line} has not"
        assert_equal named.select { |_, platforms| platforms.include?(platform) }.keys.sort, patches.sort, "#{line}: #{platform}"
      end
      assert_empty named.values.flatten.uniq - series.keys, "a patch of #{line} names a platform with no series"
    end
  end

  def test_one_line_records_a_commit_of_ruby_s_master_and_master_s_version_is_of_that_line
    records = LINES.select { |line| File.file?(File.join(Patch::ROOT, line, "master.yml")) }

    assert_equal 1, records.size, "lines that record Ruby's master: #{records}"
    assert_includes RUBY_LINES, records.first
    assert_equal records.first, record(records.first).fetch("version")[/\A\d+\.\d+/]
  end

  def test_the_record_names_its_commit_by_the_whole_hash_and_the_image_that_makes_its_source_by_digest
    line = LINES.find { |each| File.file?(File.join(Patch::ROOT, each, "master.yml")) }
    record = record(line)

    assert_match(/\A\h{40}\z/, record.fetch("revision"))
    assert_match(/@sha256:\h{64}\z/, record.fetch("image"))
  end

  def test_a_line_has_a_source_yml_unless_it_is_the_line_that_records_ruby_s_master
    unpinned = LINES.reject { |line| File.file?(File.join(Patch::ROOT, line, "source.yml")) }
    recording = LINES.select { |line| File.file?(File.join(Patch::ROOT, line, "master.yml")) }

    assert_empty unpinned - recording, "lines with no release to prove their series against, and no commit of master"
  end

  private def record(line) = YAML.safe_load_file(File.join(Patch::ROOT, line, "master.yml"))

  private def each_patch
    LINES.each do |line|
      folder = File.join(Patch::ROOT, line)
      Dir.glob("*.patch", base: folder).sort.each { |file| yield "#{line}/#{file}", File.read(File.join(folder, file)) }
    end
  end
end
