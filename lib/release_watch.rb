# frozen_string_literal: true

require_relative "ruby_releases"
require_relative "ruby_tag"
require_relative "source_pin"

module ReleaseWatch
  def self.move(root, releases, repository: RubyTag::REPOSITORY)
    Dir.glob(File.join(root, "[0-9]*.[0-9]*", "source.yml")).sort.filter_map do |path|
      line = File.basename(File.dirname(path))
      pin = SourcePin.new(path)
      from = pin.version
      newest = releases.newest(line)
      next unless newest && (RubyReleases.order(newest.version) <=> RubyReleases.order(from)).positive?

      pin.move_to(newest, RubyTag.revision(newest.version, repository:))
      [line, from, newest.version]
    end
  end
end
