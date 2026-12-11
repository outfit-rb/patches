# frozen_string_literal: true

require "open3"
require "yaml"

class Series
  class Failure < StandardError; end

  attr_reader :patches

  def self.load(line, platform)
    names = YAML.safe_load_file(File.join(line, "series.yml")).fetch(platform) do
      raise Failure, "#{File.basename(line)} has no series for #{platform}"
    end
    new(names.map { |name| File.expand_path("#{name}.patch", line) })
  end

  def initialize(patches)
    @patches = patches
  end

  def apply(source)
    @patches.each do |patch|
      %w[--check --apply].each do |mode|
        out, status = Open3.capture2e("git", "apply", mode, patch, chdir: source)
        raise Failure, "#{File.basename(patch)} does not apply to #{source}:\n#{out}" unless status.success?
      end
    end
  end
end
