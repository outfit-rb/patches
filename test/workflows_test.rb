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
  end

  private def workflow(name) = File.read(File.join(Patch::ROOT, ".github", "workflows", name))
end
