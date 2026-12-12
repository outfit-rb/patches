# frozen_string_literal: true

require "fileutils"
require "json"
require "rubygems/package"
require "yaml"
require "zlib"

class Snapshot < Data.define(:date, :url, :sha256, :revision, :version)
  class Error < StandardError; end

  BASE = "https://cache.ruby-lang.org/pub/ruby/snapshot/"

  INDEX = "#{BASE}snapshot-master.json".freeze

  FILE = "master.yml"

  HEADERS = %w[revision.h version.h include/ruby/version.h].freeze

  # Each pin begins with why it is a tarball that Ruby serves for a day,
  # since a reader who finds only the pin would ask.
  COMMENT = <<~YAML
    # The day's snapshot of Ruby's master that each series of this folder
    # applies to, as well as to the release in source.yml, as Ruby publishes
    # its tarball, by that tarball's SHA-256, with the day Ruby made it.
    # Ruby serves only its newest snapshot at its URL, so once Ruby has made
    # the next one, bin/check finds this tarball only in tmp/, where an
    # earlier run kept it. Ruby's repository holds no configure, which some
    # patches change, so of master's source only a snapshot holds every file
    # these patches change.
  YAML

  Index = Data.define(:date, :url, :sha256)

  def self.index(json)
    entry = JSON.parse(json).first or raise Error, "Ruby's index of master's snapshot lists no snapshot"
    Index.new(date: entry.fetch("date"), url: "#{BASE}#{entry.dig('filename', 'gz')}", sha256: entry.dig("sha256", "gz"))
  end

  def self.from(index, tarball)
    headers = read(tarball)
    revision = define(headers, "revision.h", "RUBY_REVISION", /"(\h+)"/)
    major, minor = %w[MAJOR MINOR].map { |part| define(headers, "include/ruby/version.h", "RUBY_API_VERSION_#{part}", /(\d+)/) }
    teeny = define(headers, "version.h", "RUBY_VERSION_TEENY", /(\d+)/)
    dev = define(headers, "version.h", "RUBY_PATCHLEVEL", /(-?\d+)/) == "-1"
    new(**index.to_h, revision:, version: "#{major}.#{minor}.#{teeny}#{'-dev' if dev}")
  end

  def self.pinned(root)
    found = Dir.glob(File.join(root, "[0-9]*.[0-9]*", FILE)).first
    found && YAML.safe_load_file(found)
  end

  # The text of each of HEADERS in the gzip tarball +path+, by its path
  # under the tarball's top folder.
  private_class_method def self.read(path)
    Zlib::GzipReader.open(path) do |gzip|
      Gem::Package::TarReader.new(gzip).each_with_object({}) do |entry, found|
        name = entry.full_name.split("/", 2).last
        found[name] = entry.read if HEADERS.include?(name)
        break found if found.size == HEADERS.size
      end
    end
  end

  private_class_method def self.define(headers, file, name, value)
    text = headers.fetch(file) { raise Error, "the tarball has no #{file}" }
    text[/^#\s*define #{name} #{value.source}/, 1] or raise Error, "#{file} defines no #{name}"
  end

  def line = version[/\A\d+\.\d+/]

  def write(root)
    folder = File.join(root, line)
    raise Error, "Ruby's master is #{version}, and there is no folder #{line}" unless File.directory?(folder)

    Dir.glob(File.join(root, "[0-9]*.[0-9]*", FILE)).each { |path| FileUtils.rm_f(path) }
    fields = { "revision" => revision, "url" => url, "sha256" => sha256, "date" => date, "version" => version }
    File.join(folder, FILE).tap { |path| File.write(path, COMMENT + YAML.dump(fields).delete_prefix("---\n")) }
  end
end
