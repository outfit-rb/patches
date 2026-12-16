# frozen_string_literal: true

require "fileutils"
require_relative "support/origin"
require_relative "test_helper"
require_relative "../lib/build_tools"

# outfit-rb/build-tools at the commit a workflow of this repository
# calls it at, checked out where bin/check runs its script that makes
# Ruby's source from a record of a commit of master.
class BuildToolsTest < Minitest::Test
  SCRIPT = ".github/scripts/ruby-source.sh"

  # The path of the repository that every test fetches from, and its two
  # commits.
  def self.origin
    @origin ||= begin
      path = Dir.mktmpdir
      Minitest.after_run { FileUtils.rm_rf(path) }
      [path, [Origin.commit(path, "script", SCRIPT => "#!/bin/sh\necho first\n"), Origin.commit(path, "later", "later.txt" => "later\n")]]
    end
  end

  def setup
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_pinned_gives_the_commit_a_workflow_calls_source_yml_at
    first = "a" * 40
    workflow = <<~YAML
      jobs:
        source:
          uses: outfit-rb/build-tools/.github/workflows/source.yml@#{first} # v0.10.0
          with:
            ref: #{first} # v0.10.0
    YAML

    assert_equal first, BuildTools.pinned(workflow)
  end

  def test_pinned_refuses_a_workflow_that_does_not_call_source_yml
    error = assert_raises(BuildTools::Error) { BuildTools.pinned("jobs:\n  check:\n    uses: actions/checkout@#{"a" * 40}\n") }

    assert_equal "the workflow calls no outfit-rb/build-tools/.github/workflows/source.yml at a commit", error.message
  end

  def test_pinned_refuses_a_workflow_that_calls_source_yml_at_two_commits
    workflow = %w[a b].map { |digit| "    uses: outfit-rb/build-tools/.github/workflows/source.yml@#{digit * 40}\n" }.join

    error = assert_raises(BuildTools::Error) { BuildTools.pinned(workflow) }

    assert_equal "the workflow calls outfit-rb/build-tools/.github/workflows/source.yml at more than one commit: #{"a" * 40}, #{"b" * 40}", error.message
  end

  def test_engine_is_true_for_docker_in_a_folder_of_the_path
    program("docker.exe")

    assert BuildTools.engine?(path: @dir, extensions: [".exe"])
  end

  def test_engine_is_true_for_podman_after_a_folder_without_one
    program("podman.exe", folder: File.join(@dir, "bin"))

    assert BuildTools.engine?(path: [@dir, File.join(@dir, "bin")].join(File::PATH_SEPARATOR), extensions: [".exe"])
  end

  def test_engine_takes_a_program_of_the_name_alone_as_the_system_does
    path = program("docker")

    assert_equal File.executable?(path), BuildTools.engine?(path: @dir, extensions: [])
  end

  def test_engine_is_false_when_the_path_has_neither
    program("docker-compose.exe")
    FileUtils.mkdir_p(File.join(@dir, "podman.exe"))

    refute BuildTools.engine?(path: @dir, extensions: [".exe"])
  end

  def test_engine_is_false_for_an_empty_path
    refute BuildTools.engine?(path: "", extensions: [])
  end

  def test_checkout_holds_the_commit_asked_for_and_no_later_one
    folder = File.join(@dir, "tools")

    tools = checkout(first, folder, origin)

    assert_equal [first, false], [git(folder, "rev-parse", "HEAD").strip, File.exist?(File.join(folder, "later.txt"))]
    assert_equal folder, tools.folder
  end

  def test_checkout_fetches_nothing_when_the_folder_holds_the_commit_already
    folder = File.join(@dir, "tools")
    checkout(first, folder, origin)

    checkout(first, folder, File.join(@dir, "gone"))

    assert_equal first, git(folder, "rev-parse", "HEAD").strip
  end

  def test_checkout_leaves_no_folder_when_the_commit_can_not_be_fetched
    folder = File.join(@dir, "tools")

    error = assert_raises(BuildTools::Error) { checkout("0" * 40, folder, origin) }

    assert_match(/\Agit .*fetch.* failed/, error.message)
    assert_empty Dir.children(@dir)
  end

  def test_checkout_replaces_a_folder_that_holds_another_commit
    folder = File.join(@dir, "tools")
    checkout(first, folder, origin)

    checkout(second, folder, origin)

    assert_equal second, git(folder, "rev-parse", "HEAD").strip
  end

  def test_make_source_runs_the_script_that_makes_a_tarball_from_the_record
    tools = BuildTools.new(File.join(@dir, "kit"))
    script(tools, "mkdir -p \"$3\"\necho \"$@\" > \"$3/arguments\"\necho tarball > \"$3/ruby-source.tar.gz\"\n")

    tarball = tools.make_source("4.1/master.yml", File.join(@dir, "made"))

    assert_equal File.join(@dir, "made", "ruby-source.tar.gz"), tarball
    assert_equal "make 4.1/master.yml #{File.join(@dir, 'made')}\n", File.read(File.join(@dir, "made", "arguments"))
  end

  def test_make_source_refuses_when_the_script_fails
    tools = BuildTools.new(File.join(@dir, "kit"))
    script(tools, "exit 3\n")

    error = assert_raises(BuildTools::Error) { tools.make_source("4.1/master.yml", File.join(@dir, "made")) }

    assert_match(/\Aruby-source.sh make 4.1\/master.yml .* failed with status 3\z/, error.message)
  end

  # An executable file called +name+ in +folder+, and its path.
  private def program(name, folder: @dir)
    FileUtils.mkdir_p(folder)
    File.join(folder, name).tap do |path|
      File.write(path, "")
      File.chmod(0o755, path)
    end
  end

  # A script at SCRIPT in +tools+ that is a shell script of +body+.
  private def script(tools, body)
    path = File.join(tools.folder, SCRIPT)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "#!/bin/sh\nset -eu\n#{body}")
  end

  # The repository whose first commit holds the script and whose second
  # holds one more file, made once for every test, as none changes it.
  private def origin = self.class.origin.first

  private def first = self.class.origin.last.first

  private def second = self.class.origin.last.last

  private def checkout(commit, folder, repository)
    capture_io { return BuildTools.checkout(commit, folder, repository:) }
  end

  private def git(folder, *arguments) = Origin.git(folder, *arguments)
end
