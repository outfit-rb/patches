# frozen_string_literal: true

class RubyReleases
  class Error < StandardError; end

  VERSION = /\A(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)(?:-(?<stage>preview|rc)(?<number>\d+))?\z/

  # A preview comes before an rc, and an rc before the release.
  STAGES = { "preview" => 0, "rc" => 1, nil => 2 }.freeze

  Release = Data.define(:version, :url, :sha256) do
    def line = version[/\A\d+\.\d+/]
  end

  def self.parse(index)
    new(index.each_line.drop(1).filter_map { |row| release(*row.chomp.split("\t")) })
  end

  def self.release(name, url, _sha1, sha256, *)
    version = name.delete_prefix("ruby-")
    Release.new(version:, url:, sha256:) if name.start_with?("ruby-") && VERSION.match?(version) && url.end_with?(".tar.gz")
  end
  private_class_method :release

  def self.order(version)
    parts = VERSION.match(version) or raise Error, "no order for the Ruby version #{version.inspect}"
    [parts[:major], parts[:minor], parts[:patch]].map(&:to_i) + [STAGES.fetch(parts[:stage]), parts[:number].to_i]
  end

  def initialize(releases)
    @releases = releases
  end

  def newest(line)
    @releases.select { |release| release.line == line }.max_by { |release| self.class.order(release.version) }
  end
end
