# frozen_string_literal: true

require "fileutils"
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

  def copy_changed_files(source, destination)
    # Git matches a patch against each file it changes and no other, so a
    # series that applies to these files applies to the whole source.
    FileUtils.mkdir_p(destination)
    changed_paths.each do |path|
      from = inside(source, path)
      to = inside(destination, path)
      next unless File.file?(from)

      FileUtils.mkdir_p(File.dirname(to))
      FileUtils.cp(from, to)
    end
    destination
  end

  def apply(source)
    environment = no_repository_around(source)
    @patches.each do |patch|
      %w[--check --apply].each do |mode|
        out, status = Open3.capture2e(environment, "git", "apply", mode, patch, chdir: source)
        raise Failure, "#{File.basename(patch)} does not apply to #{source}:\n#{out}" unless status.success?
      end
    end
  end

  # In a subfolder of a repository, git apply skips a patch that has a
  # "diff --git" header, and exits 0. So git must find no repository
  # around +source+: it looks in no ceiling directory or above, and
  # these two variables would name one without a look.
  private def no_repository_around(source)
    {"GIT_CEILING_DIRECTORIES" => File.dirname(File.realpath(source)), "GIT_DIR" => nil, "GIT_WORK_TREE" => nil}
  end

  private def changed_paths
    # Given no patch, git apply reads one from standard input.
    return [] if @patches.empty?

    out, error, status = Open3.capture3("git", "apply", "--numstat", "-z", *@patches)
    raise Failure, "git can't read the patches:\n#{error}" unless status.success?

    out.split("\0").map { |entry| entry.split("\t", 3).last }.uniq
  end

  private def inside(folder, path)
    File.join(folder, path).tap do |full|
      root = File.expand_path(folder)
      raise Failure, "a patch changes #{path}, outside #{folder}" unless File.expand_path(full).start_with?(root + File::SEPARATOR)
    end
  end
end
