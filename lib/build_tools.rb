# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"

class BuildTools
  class Error < StandardError; end

  REPOSITORY = "https://github.com/outfit-rb/build-tools.git"

  SOURCE = "outfit-rb/build-tools/.github/workflows/source.yml"

  SCRIPT = File.join(".github", "scripts", "ruby-source.sh")

  # git gives up on a fetch that stalls: under 1,000 bytes a second for a
  # minute.
  SLOW = %w[-c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60].freeze

  # The programs whose containers the script makes Ruby's source in, in the
  # order it tries them.
  ENGINES = %w[docker podman].freeze

  attr_reader :folder

  def self.pinned(workflow)
    commits = workflow.scan(/#{Regexp.escape(SOURCE)}@(\h{40})/).flatten.uniq
    raise Error, "the workflow calls no #{SOURCE} at a commit" if commits.empty?
    raise Error, "the workflow calls #{SOURCE} at more than one commit: #{commits.join(', ')}" unless commits.one?

    commits.first
  end

  def self.engine?(path: ENV.fetch("PATH", ""), extensions: ENV.fetch("PATHEXT", "").split(File::PATH_SEPARATOR))
    path.split(File::PATH_SEPARATOR).product(ENGINES, [""] + extensions).any? do |folder, engine, extension|
      program = File.join(folder, engine + extension)
      File.file?(program) && File.executable?(program)
    end
  end

  def self.checkout(commit, folder, repository: REPOSITORY)
    return new(folder) if head(folder) == commit

    # A fetch that fails leaves nothing at +folder+, which the next run
    # would take for a checkout.
    FileUtils.mkdir_p(File.dirname(folder))
    staging = Dir.mktmpdir("build-tools", File.dirname(folder))
    begin
      warn "Fetching #{commit} of #{repository}"
      git(staging, "init", "--quiet")
      git(staging, *SLOW, "fetch", "--quiet", "--depth", "1", repository, commit)
      git(staging, "checkout", "--quiet", "--detach", commit)
      FileUtils.rm_rf(folder)
      File.rename(staging, folder)
    ensure
      FileUtils.rm_rf(staging)
    end
    new(folder)
  end

  def initialize(folder)
    @folder = folder
  end

  def make_source(record, destination)
    command = ["sh", File.join(folder, SCRIPT), "make", record, destination]
    system(*command) or raise Error, "ruby-source.sh make #{record} #{destination} failed with status #{$?.exitstatus}"
    File.join(destination, "ruby-source.tar.gz")
  end

  def self.head(folder)
    return unless File.directory?(File.join(folder, ".git"))

    out, status = Open3.capture2e("git", "rev-parse", "HEAD", chdir: folder)
    out.strip if status.success?
  end

  def self.git(folder, *arguments)
    out, status = Open3.capture2e("git", *arguments, chdir: folder)
    raise Error, "git #{arguments.join(' ')} failed in #{folder}:\n#{out}" unless status.success?

    out
  end

  private_class_method :head, :git
end
