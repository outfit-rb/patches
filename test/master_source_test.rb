# frozen_string_literal: true

require "digest"
require "fileutils"
require "open3"
require_relative "support/origin"
require_relative "test_helper"
require_relative "../lib/master_source"

# Ruby's source at a commit of master, made with the computer's git and
# autoconf where it has no docker or podman to make it in a container.
class MasterSourceTest < Minitest::Test
  AUTOGEN = "#!/bin/sh\nprintf '%s\\n' \"$WANT_AUTOCONF\" > configure\n"

  def setup
    @dir = Dir.mktmpdir
    @origin = File.join(@dir, "origin")
    @revision = Origin.commit(@origin, "master", "autogen.sh" => AUTOGEN, "lib/file.rb" => "text\n")
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_make_gives_the_commits_files_and_the_configure_that_autogen_makes
    folder = File.join(@dir, "source")

    make(folder, autoconf: "2.72")

    assert_equal ["text\n", "2.72\n"], [File.read(File.join(folder, "lib", "file.rb")), File.read(File.join(folder, "configure"))]
  end

  def test_make_leaves_no_checkout_of_git_in_the_folder
    folder = File.join(@dir, "source")

    make(folder)

    refute_path_exists File.join(folder, ".git")
  end

  def test_make_keeps_the_commits_line_endings_where_git_converts_them
    global = File.join(@dir, "gitconfig")
    File.write(global, "[core]\n\tautocrlf = true\n")
    folder = File.join(@dir, "source")

    with_env("GIT_CONFIG_GLOBAL" => global) { make(folder) }

    assert_equal "text\n", File.binread(File.join(folder, "lib", "file.rb"))
  end

  def test_make_fetches_nothing_when_the_folder_holds_the_source_already
    folder = File.join(@dir, "source")
    make(folder)

    make(folder, repository: File.join(@dir, "gone"))

    assert_equal "text\n", File.read(File.join(folder, "lib", "file.rb"))
  end

  def test_make_refuses_files_that_are_not_the_ones_the_record_pins
    error = assert_raises(MasterSource::Error) { make(File.join(@dir, "source"), sha256: "0" * 64) }

    assert_equal "Ruby's master at #{@revision} has files whose SHA-256 is #{archive_sha256}, not #{'0' * 64}, which the record pins", error.message
    assert_equal ["origin"], Dir.children(@dir)
  end

  def test_make_refuses_a_commit_the_repository_does_not_have
    error = assert_raises(MasterSource::Error) { make(File.join(@dir, "source"), revision: "0" * 40, sha256: "0" * 64) }

    assert_match(/\Agit .*fetch.* failed/, error.message)
    assert_equal ["origin"], Dir.children(@dir)
  end

  def test_make_refuses_when_autogen_fails
    revision = Origin.commit(@origin, "failing autogen", "autogen.sh" => "#!/bin/sh\necho autoreconf: not found\nexit 127\n")

    error = assert_raises(MasterSource::Error) { make(File.join(@dir, "source"), revision:, sha256: archive_sha256(revision)) }

    assert_match(/\Aautogen.sh failed with status 127 in .*:\nautoreconf: not found\n\z/, error.message)
    assert_equal ["origin"], Dir.children(@dir)
  end

  def test_make_refuses_when_autogen_finishes_without_a_configure
    revision = Origin.commit(@origin, "idle autogen", "autogen.sh" => "#!/bin/sh\n")

    error = assert_raises(MasterSource::Error) { make(File.join(@dir, "source"), revision:, sha256: archive_sha256(revision)) }

    assert_match(/\Aautogen.sh finished without a configure in /, error.message)
  end

  private def make(folder, revision: @revision, sha256: archive_sha256(revision), repository: @origin, autoconf: "2.72")
    capture_io { return MasterSource.make(revision, sha256, folder, repository:, autoconf:) }
  end

  # The SHA-256 of the tar of the files of +revision+, as the record of a
  # commit pins them.
  private def archive_sha256(revision = @revision)
    tar, status = Open3.capture2("git", "-c", "core.autocrlf=false", "archive", "--format=tar", revision, chdir: @origin, binmode: true)
    assert status.success?
    Digest::SHA256.hexdigest(tar)
  end

  private def with_env(changes)
    before = changes.keys.to_h { |name| [name, ENV.fetch(name, nil)] }
    ENV.update(changes)
    yield
  ensure
    ENV.update(before)
  end
end
