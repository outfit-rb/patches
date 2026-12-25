# frozen_string_literal: true

require_relative "download"
require_relative "ruby_releases"
require_relative "ruby_tag"
require_relative "source_pin"

module ReleaseWatch
  def self.move(root, releases, repository: RubyTag::REPOSITORY)
    Dir.glob(File.join(root, "[0-9]*.[0-9]*", "source.yml")).sort.filter_map do |path|
      line = File.basename(File.dirname(path))
      pin = SourcePin.new(path)
      from = pin.version
      newest = releases.newer(line, from).find { |release| out?(release) } or next
      raise RubyReleases::Error, "Ruby lists no SHA-256 for the tarball of #{newest.version}" unless newest.sha256

      pin.move_to(newest, RubyTag.revision(newest.version, repository:))
      [line, from, newest.version]
    end
  end

  # Ruby's maintainers can list a release before they publish its tarball.
  def self.out?(release)
    return true if release.url && Download.served?(release.url)

    warn "Ruby #{release.version} is on its way: Ruby lists it, and its tarball can't be downloaded yet"
    false
  end
  private_class_method :out?
end
