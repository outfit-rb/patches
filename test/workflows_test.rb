# frozen_string_literal: true

require "yaml"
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

  # A scheduled run that can't finish moves nothing, and a person finds
  # out only from the issue its last step writes.
  SCHEDULED = %w[releases.yml snapshot.yml].freeze

  def test_each_scheduled_workflow_ends_with_a_step_that_runs_when_an_earlier_one_failed_and_the_job_alone_writes_issues
    SCHEDULED.each do |name|
      yaml = YAML.safe_load_file(workflow_path(name))
      job = yaml.fetch("jobs").fetch("move")

      assert_equal "failure()", job.fetch("steps").last["if"], "#{name}'s last step"
      assert_equal "write", job.fetch("permissions").fetch("issues"), "#{name}'s job"
      assert_empty yaml.fetch("permissions"), "#{name}'s permissions for its jobs"
    end
  end

  def test_the_last_step_opens_the_issue_of_the_workflow_when_none_is_open
    SCHEDULED.each do |name|
      title = title_of(name)
      calls = run_last_step(name, open_issues: "9\tThe Other workflow can't finish")

      assert_equal ["issue create --title #{title} --body #{RUN} failed at: #{STEP}.\n\n#{LATER}"], calls, name
    end
  end

  def test_the_last_step_comments_on_the_open_issue_with_exactly_the_title_of_the_workflow
    SCHEDULED.each do |name|
      title = title_of(name)
      open_issues = "7\t#{title} at all\n5\t#{title}\n3\t#{title}"

      assert_equal ["issue comment 5 --body #{RUN} failed at: #{STEP}."], run_last_step(name, open_issues:), name
    end
  end

  RUN = "https://github.com/outfit-rb/patches/actions/runs/42"
  STEP = "Check every series against the release"
  LATER = "Its next run tries again. While this issue is open, each run that fails comments here."

  # What gh answers, as the script asks it: the failed steps of a run and
  # the open issues, as number and title. Every call is logged.
  STUB_GH = <<~'SH'
    #!/bin/sh
    printf '%s\n' "$*" >> "$STUB_LOG"
    case "$1 $2" in
      "run view") printf '%s' "$STUB_STEPS" ;;
      "issue list") printf '%b\n' "$STUB_ISSUES" ;;
    esac
  SH

  private def title_of(name) = "The #{YAML.safe_load_file(workflow_path(name)).fetch('name')} workflow can't finish"

  private def workflow_path(name) = File.join(Patch::ROOT, ".github", "workflows", name)

  # Runs the last step of the workflow +name+ as YAML parsed its +run+,
  # with the environment the step declares, against a gh that records its
  # arguments. Returns the arguments of each call that wrote an issue,
  # one string for each.
  private def run_last_step(name, open_issues:)
    yaml = YAML.safe_load_file(workflow_path(name))
    step = yaml.fetch("jobs").fetch("move").fetch("steps").last
    Dir.mktmpdir do |dir|
      log = File.join(dir, "calls")
      File.write(File.join(dir, "gh"), STUB_GH)
      File.chmod(0o755, File.join(dir, "gh"))
      env = step.fetch("env").transform_values { |value| expand(value, yaml.fetch("name")) }
      env.merge!("PATH" => [dir, ENV.fetch("PATH")].join(File::PATH_SEPARATOR), "GITHUB_RUN_ID" => "42",
                 "STUB_LOG" => log, "STUB_ISSUES" => open_issues, "STUB_STEPS" => STEP)
      out, status = Open3.capture2e(env, "sh", "-c", step.fetch("run"), chdir: Patch::ROOT)
      assert status.success?, out
      File.read(log).split(/^(?=run view|issue )/).reject { |call| call.start_with?("run view", "issue list") }.map(&:chomp)
    end
  end

  # The value of each expression of +value+ as GitHub gives it in run 42
  # of the workflow called +workflow+.
  private def expand(value, workflow)
    values = { "github.token" => "token", "github.repository" => "outfit-rb/patches", "github.server_url" => "https://github.com",
               "github.run_id" => "42", "github.workflow" => workflow }
    value.gsub(/\$\{\{ ([a-z_.]+) \}\}/) { values.fetch(Regexp.last_match(1)) }
  end

  private def workflow(name) = File.read(File.join(Patch::ROOT, ".github", "workflows", name))
end
