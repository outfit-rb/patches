# frozen_string_literal: true

require "open3"
require "yaml"

# One platform's series of patches from one line of this repository,
# applied in order to a tree of Ruby's source with git apply, which
# applies a patch only where every line of its context matches.
class Series
  # Raised when a patch does not apply, naming it and what git said.
  class Failure < StandardError; end

  attr_reader :patches

  # The series of +platform+ in the line folder +line+ (its series.yml).
  def self.load(line, platform)
    names = YAML.safe_load_file(File.join(line, "series.yml")).fetch(platform) do
      raise Failure, "#{File.basename(line)} has no series for #{platform}"
    end
    new(names.map { |name| File.expand_path("#{name}.patch", line) })
  end

  def initialize(patches)
    @patches = patches
  end

  # Applies each patch, in order, to the source tree +source+, checking
  # first that it applies whole. Raises Failure at the first that does
  # not, leaving the ones before it applied.
  def apply(source)
    @patches.each do |patch|
      %w[--check --apply].each do |mode|
        out, status = Open3.capture2e("git", "apply", mode, patch, chdir: source)
        raise Failure, "#{File.basename(patch)} does not apply to #{source}:\n#{out}" unless status.success?
      end
    end
  end
end
