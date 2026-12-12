# frozen_string_literal: true

require "yaml"
require_relative "test_helper"

# What every line of patches holds: patches that each say why and where,
# and a series for each platform that names only patches there are, and
# takes every patch whose header names that platform; and the one line
# that Ruby's master is of, which pins master's snapshot too.
class PatchesTest < Minitest::Test
  LINES = Dir.glob(File.join(Patch::ROOT, "[0-9]*.[0-9]*")).select { |path| File.directory?(path) }.sort

  def test_there_is_a_line_of_patches
    refute_empty LINES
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
      series = YAML.safe_load_file(File.join(line, "series.yml"))
      named = Dir.glob("*.patch", base: line).to_h do |file|
        [File.basename(file, ".patch"), File.read(File.join(line, file))[/^Platforms: (.*)$/, 1].split(", ")]
      end
      series.each do |platform, patches|
        assert_empty patches - named.keys, "#{platform}'s series names patches #{File.basename(line)} has not"
        assert_equal named.select { |_, platforms| platforms.include?(platform) }.keys.sort, patches.sort, platform
      end
      assert_empty named.values.flatten.uniq - series.keys, "a patch names a platform with no series"
    end
  end

  def test_one_line_pins_ruby_s_master_and_master_s_version_is_of_that_line
    pins = LINES.select { |line| File.file?(File.join(line, "master.yml")) }

    assert_equal 1, pins.size, "lines that pin Ruby's master: #{pins.map { |line| File.basename(line) }}"
    assert_equal File.basename(pins.first), YAML.safe_load_file(File.join(pins.first, "master.yml")).fetch("version")[/\A\d+\.\d+/]
  end

  private def each_patch
    LINES.each do |line|
      Dir.glob("*.patch", base: line).sort.each { |file| yield "#{File.basename(line)}/#{file}", File.read(File.join(line, file)) }
    end
  end
end
