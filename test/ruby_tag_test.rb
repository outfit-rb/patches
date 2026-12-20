# frozen_string_literal: true

require "fileutils"
require "socket"
require_relative "support/origin"
require_relative "test_helper"
require_relative "../lib/ruby_tag"

# The commit that Ruby's repository tags a release at.
class RubyTagTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @origin = File.join(@dir, "origin")
    @commit = Origin.commit(@origin, "release", "version.h" => "4.1.0\n")
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_revision_is_the_first_ten_characters_of_the_commit_a_tag_names
    Origin.git(@origin, "tag", "v4.1.0")

    assert_equal @commit[0, 10], revision("4.1.0")
  end

  def test_revision_is_the_commit_an_annotated_tag_points_at
    Origin.git(@origin, "-c", "user.name=Tester", "-c", "user.email=tester@example.com", "tag", "-a", "-m", "Ruby 4.1.0", "v4.1.0")

    assert_equal @commit[0, 10], revision("4.1.0")
  end

  def test_revision_takes_the_tag_of_the_version_asked_for
    Origin.git(@origin, "tag", "v4.1.0-rc1")
    later = Origin.commit(@origin, "later", "version.h" => "4.1.0 final\n")
    Origin.git(@origin, "tag", "v4.1.0")

    assert_equal [@commit[0, 10], later[0, 10]], [revision("4.1.0-rc1"), revision("4.1.0")]
  end

  def test_revision_refuses_a_version_whose_tag_the_repository_lacks
    error = assert_raises(RubyTag::Error) { revision("4.1.0") }

    assert_equal "#{@origin} has no tag v4.1.0", error.message
  end

  def test_revision_refuses_a_repository_git_cannot_reach
    error = assert_raises(RubyTag::Error) { revision("4.1.0", repository: File.join(@dir, "gone")) }

    assert_match(/\Agit .*ls-remote.* failed/, error.message)
  end

  def test_revision_gives_up_on_a_server_that_never_answers
    server = TCPServer.new("127.0.0.1", 0)
    repository = "http://127.0.0.1:#{server.addr[1]}/ruby.git"

    error = assert_raises(RubyTag::Error) { revision("4.1.0", repository:, timeout: 0.5) }

    assert_equal "git ls-remote #{repository} gave no answer in 0.5 seconds", error.message
  ensure
    server&.close
  end

  def test_revision_says_on_standard_error_what_it_looks_up
    Origin.git(@origin, "tag", "v4.1.0")

    _, error = capture_io { RubyTag.revision("4.1.0", repository: @origin) }

    assert_equal "Looking up the tag v4.1.0 of Ruby in #{@origin}\n", error
  end

  private def revision(version, repository: @origin, **limit)
    capture_io { return RubyTag.revision(version, repository:, **limit) }
  end
end
