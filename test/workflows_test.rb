# frozen_string_literal: true

require_relative "test_helper"
require_relative "../lib/build_tools"

# The workflows that make Ruby's source from the record of a commit of
# master use outfit-rb/build-tools' code at one commit, which bin/check
# reads from ci.yml.
class WorkflowsTest < Minitest::Test
  def test_every_workflow_names_the_one_commit_of_build_tools_that_ci_calls_source_yml_at
    pinned = BuildTools.pinned(workflow("ci.yml"))

    assert_equal [pinned], workflow("ci.yml").scan(/^\s+ref: (\h{40})\b/).flatten.uniq, "ci.yml's ref of source.yml"
    assert_equal [pinned], workflow("snapshot.yml").scan(/(?<!@)\b\h{40}\b/).uniq, "snapshot.yml's checkout of build-tools"
    assert_equal [pinned], workflow("releases.yml").scan(/(?<!@)\b\h{40}\b/).uniq, "releases.yml's checkout of build-tools"
  end

  # outfit-rb/build-tools' pin watch runs at 06:37 UTC, and a caller's
  # move to a release applies series proven against it only if the pin
  # moved first, and CI proved it, which takes up to an hour.
  def test_releases_moves_the_pins_before_build_tools_pin_watch_runs
    minute, hour = workflow("releases.yml")[/cron: "(\d+ \d+) \* \* \*"/, 1].split.map(&:to_i)

    assert_operator hour * 60 + minute, :<, 6 * 60 + 37 - 60
  end

  private def workflow(name) = File.read(File.join(Patch::ROOT, ".github", "workflows", name))
end
