# frozen_string_literal: true

require "fileutils"
require "open3"

# A git repository made for a test, to fetch from as a stand-in for a
# project's repository on a server.
module Origin
  # Makes a commit in the repository at +repository+, which it makes if it
  # isn't one yet, with the text of each of +files+ at its path, and
  # returns the commit's hash.
  def self.commit(repository, message, files)
    FileUtils.mkdir_p(repository)
    git(repository, "init", "--quiet") unless File.directory?(File.join(repository, ".git"))
    files.each do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(repository, path)))
      File.binwrite(File.join(repository, path), text)
    end
    git(repository, "add", "-A")
    git(repository, "-c", "user.name=Tester", "-c", "user.email=tester@example.com", "commit", "--quiet", "-m", message)
    git(repository, "rev-parse", "HEAD").strip
  end

  # What git prints when run in +folder+ with +arguments+. Raises when git
  # fails.
  def self.git(folder, *arguments)
    out, status = Open3.capture2e("git", *arguments, chdir: folder)
    raise "git #{arguments.join(' ')} failed:\n#{out}" unless status.success?

    out
  end
end
