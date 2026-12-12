# frozen_string_literal: true

require "fileutils"
require "rubygems/package"
require "yaml"
require "zlib"
require_relative "test_helper"
require_relative "../lib/snapshot"

# The day's snapshot of Ruby's master, read from Ruby's index of it and
# the headers in its tarball, and pinned in the folder of the line of
# Ruby that master's version is of.
class SnapshotTest < Minitest::Test
  INDEX = <<~JSON
    [{"date":"2026-12-11","filename":{"gz":"snapshot-master.tar.gz","xz":"snapshot-master.tar.xz"},
      "sha256":{"gz":"#{'d' * 64}","xz":"#{'e' * 64}"}}]
  JSON

  def setup
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_the_index_gives_the_day_and_the_gzip_tarball_with_its_sha256
    index = Snapshot.index(INDEX)

    assert_equal ["2026-12-11", "https://cache.ruby-lang.org/pub/ruby/snapshot/snapshot-master.tar.gz", "d" * 64],
      [index.date, index.url, index.sha256]
  end

  def test_an_index_that_lists_no_snapshot_is_refused
    error = assert_raises(Snapshot::Error) { Snapshot.index("[]") }

    assert_equal "Ruby's index of master's snapshot lists no snapshot", error.message
  end

  def test_the_tarball_gives_the_revision_and_master_s_version
    snapshot = Snapshot.from(Snapshot.index(INDEX), tarball(minor: 1, patchlevel: -1))

    assert_equal ["8e92f5f0cb", "4.1.0-dev", "4.1"], [snapshot.revision, snapshot.version, snapshot.line]
  end

  def test_a_tarball_without_a_header_is_refused
    error = assert_raises(Snapshot::Error) { Snapshot.from(Snapshot.index(INDEX), tarball(minor: 1, patchlevel: -1, without: "revision.h")) }

    assert_equal "the tarball has no revision.h", error.message
  end

  def test_the_pin_goes_in_the_line_s_folder_and_leaves_every_other
    FileUtils.mkdir_p(%w[4.0 4.1].map { |line| File.join(@dir, line) })
    File.write(File.join(@dir, "4.0", "master.yml"), "revision: 0123456789\n")
    snapshot = Snapshot.from(Snapshot.index(INDEX), tarball(minor: 1, patchlevel: -1))

    snapshot.write(@dir)

    assert_equal({ "revision" => "8e92f5f0cb", "url" => snapshot.url, "sha256" => "d" * 64, "date" => "2026-12-11", "version" => "4.1.0-dev" },
      YAML.safe_load_file(File.join(@dir, "4.1", "master.yml")))
    refute_path_exists File.join(@dir, "4.0", "master.yml")
    assert_equal snapshot.to_h.transform_keys(&:to_s).slice("sha256", "date"), Snapshot.pinned(@dir).slice("sha256", "date")
  end

  def test_a_version_with_no_folder_of_its_line_is_refused
    snapshot = Snapshot.from(Snapshot.index(INDEX), tarball(minor: 2, patchlevel: -1))

    error = assert_raises(Snapshot::Error) { snapshot.write(@dir) }

    assert_equal "Ruby's master is 4.2.0-dev, and there is no folder 4.2", error.message
  end

  def test_nothing_is_pinned_where_no_folder_has_master_yml
    assert_nil Snapshot.pinned(@dir)
  end

  # A gzip tarball, as Ruby's snapshot of master is, with the headers that
  # give its revision and version under its top folder, less +without+.
  private def tarball(minor:, patchlevel:, without: nil)
    headers = {
      "revision.h" => %(#define RUBY_REVISION "8e92f5f0cb"\n#define RUBY_FULL_REVISION "8e92f5f0cb11755f4d77b9b5a0dab15acfbe72b4"\n),
      "version.h" => "#define RUBY_VERSION_TEENY 0\n#define RUBY_PATCHLEVEL #{patchlevel}\n",
      "include/ruby/version.h" => "#define RUBY_API_VERSION_MAJOR 4\n#define RUBY_API_VERSION_MINOR #{minor}\n",
    }.except(without)
    path = File.join(@dir, "snapshot.tar.gz")
    Zlib::GzipWriter.open(path) do |gzip|
      Gem::Package::TarWriter.new(gzip) do |tar|
        tar.add_file_simple("snapshot-master/README.md", 0o644, 5) { |io| io.write("Ruby\n") }
        headers.each { |name, text| tar.add_file_simple("snapshot-master/#{name}", 0o644, text.bytesize) { |io| io.write(text) } }
      end
    end
    path
  end
end
