# frozen_string_literal: true

require "open3"
require_relative "build_tools"

module RubyTag
  class Error < StandardError; end

  REPOSITORY = "https://github.com/ruby/ruby.git"

  # Ruby tags the release 4.1.0 as v4.1.0 since 4.0, and tagged 3.4.0 as
  # v3_4_0.
  def self.revision(version, repository: REPOSITORY)
    tag = "v#{version}"
    warn "Looking up the tag #{tag} of Ruby in #{repository}"
    out, error, status = Open3.capture3("git", *BuildTools::SLOW, "ls-remote", repository, "refs/tags/#{tag}", "refs/tags/#{tag}^{}")
    raise Error, "git ls-remote #{repository} failed:\n#{error}" unless status.success?

    # An annotated tag lists twice, the second with ^{} for its commit.
    commits = out.lines.to_h { |line| line.chomp.split("\t").then { |hash, ref| [ref, hash] } }
    (commits["refs/tags/#{tag}^{}"] || commits["refs/tags/#{tag}"] or raise Error, "#{repository} has no tag #{tag}")[0, 10]
  end
end
