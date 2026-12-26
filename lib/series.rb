# frozen_string_literal: true

require "fileutils"
require "open3"
require "yaml"

class Series
  class Failure < StandardError; end

  # git apply writes a patched file with the line endings that the
  # computer's configuration and attributes files ask for, such as the
  # CRLF of Git for Windows' core.autocrlf. These have it write LF.
  # "input", unlike "false", also has it match a source checked out with
  # CRLF.
  LINE_ENDINGS = ["core.autocrlf=input", "core.attributesFile=#{File::NULL}"].flat_map { |setting| ["-c", setting] }.freeze
  private_constant :LINE_ENDINGS

  # The platform whose series another takes, in every line. visionOS's SDK
  # lacks and forbids what iOS's does, so Ruby and OpenSSL compile for it
  # with iOS's patches as they are.
  SHARED = {"visionos" => "ios"}.freeze
  private_constant :SHARED

  attr_reader :patches

  def self.load(line, platform)
    owner = SHARED.fetch(platform, platform)
    names = YAML.safe_load_file(File.join(line, "series.yml")).fetch(owner) do
      raise Failure, "#{File.basename(line)} has no series for #{owner}#{", which #{platform} takes" unless owner == platform}"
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
    environment = git_environment(source)
    @patches.each do |patch|
      %w[--check --apply].each do |mode|
        out, status = Open3.capture2e(environment, "git", *LINE_ENDINGS, "apply", mode, patch, chdir: source)
        raise Failure, "#{File.basename(patch)} does not apply to #{source}:\n#{out}" unless status.success?
      end
    end
  end

  # In a subfolder of a repository, git apply skips a patch that has a
  # "diff --git" header, and exits 0. So git must find no repository
  # around +source+: it looks in no ceiling directory or above, and
  # these two variables would name one without a look. The last keeps git
  # from the system's attributes file, which no setting of LINE_ENDINGS
  # replaces.
  private def git_environment(source)
    {"GIT_CEILING_DIRECTORIES" => File.dirname(File.realpath(source)), "GIT_DIR" => nil, "GIT_WORK_TREE" => nil, "GIT_ATTR_NOSYSTEM" => "1"}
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
