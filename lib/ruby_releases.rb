# frozen_string_literal: true

require "date"
require "yaml"

class RubyReleases
  class Error < StandardError; end

  VERSION = /\A(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)(?:-(?<stage>preview|rc)(?<number>\d+))?\z/

  # A preview comes before an rc, and an rc before the release.
  STAGES = { "preview" => 0, "rc" => 1, nil => 2 }.freeze

  Release = Data.define(:version, :url, :sha256) do
    def line = version[/\A\d+\.\d+/]
  end

  # The archive a line pins, a .tar.gz, by its key in the list.
  ARCHIVE = "gz"
  private_constant :ARCHIVE

  def self.parse(list)
    entries = YAML.safe_load(list, permitted_classes: [Date])
    raise Error, "the list of Ruby's releases can't be read: it is no list" unless entries.is_a?(Array)

    new(entries.select { |entry| VERSION.match?(entry["version"]) }.map { |entry| release(entry) })
  rescue Psych::Exception => e
    raise Error, "the list of Ruby's releases can't be read: #{e.message}"
  end

  def self.release(entry)
    Release.new(version: entry["version"], url: entry.dig("url", ARCHIVE), sha256: entry.dig("sha256", ARCHIVE))
  end
  private_class_method :release

  def self.order(version)
    parts = VERSION.match(version) or raise Error, "no order for the Ruby version #{version.inspect}"
    [parts[:major], parts[:minor], parts[:patch]].map(&:to_i) + [STAGES.fetch(parts[:stage]), parts[:number].to_i]
  end

  def initialize(releases)
    @releases = releases
  end

  def newer(line, version)
    pinned = self.class.order(version)
    ordered = @releases.select { |release| release.line == line }.sort_by { |release| self.class.order(release.version) }
    ordered.select { |release| (self.class.order(release.version) <=> pinned).positive? }.reverse
  end
end
