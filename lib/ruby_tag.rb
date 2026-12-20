# frozen_string_literal: true

require "open3"
require_relative "build_tools"

module RubyTag
  class Error < StandardError; end

  REPOSITORY = "https://github.com/ruby/ruby.git"

  # Seconds a lookup may take. git's low-speed limit ends a stalled
  # transfer, but not a connection that never opens or a server that never
  # answers.
  TIMEOUT = 60

  # Ruby tags the release 4.1.0 as v4.1.0 since 4.0, and tagged 3.4.0 as
  # v3_4_0.
  def self.revision(version, repository: REPOSITORY, timeout: TIMEOUT)
    tag = "v#{version}"
    warn "Looking up the tag #{tag} of Ruby in #{repository}"
    out, error, status = ls_remote(repository, timeout, "refs/tags/#{tag}", "refs/tags/#{tag}^{}")
    raise Error, "git ls-remote #{repository} failed:\n#{error}" unless status.success?

    # An annotated tag lists twice, the second with ^{} for its commit.
    commits = out.lines.to_h { |line| line.chomp.split("\t").then { |hash, ref| [ref, hash] } }
    (commits["refs/tags/#{tag}^{}"] || commits["refs/tags/#{tag}"] or raise Error, "#{repository} has no tag #{tag}")[0, 10]
  end

  # Open3.capture3 with a time limit, after which it kills git.
  def self.ls_remote(repository, timeout, *refs)
    Open3.popen3("git", *BuildTools::SLOW, "ls-remote", repository, *refs) do |stdin, stdout, stderr, waiter|
      stdin.close
      readers = [stdout, stderr].map { |stream| Thread.new { stream.read } }
      unless waiter.join(timeout)
        Process.kill("KILL", waiter.pid)
        readers.each(&:kill)
        raise Error, "git ls-remote #{repository} gave no answer in #{timeout} seconds"
      end
      [*readers.map(&:value), waiter.value]
    end
  end
  private_class_method :ls_remote
end
