# frozen_string_literal: true

require "yaml"

class SourcePin
  class Error < StandardError; end

  TARBALL = /\Aruby-(?<version>.+)\.tar\.gz\z/

  def initialize(path)
    @path = path
  end

  def version
    url = YAML.safe_load_file(@path).fetch("url")
    TARBALL.match(File.basename(url))&.[](:version) or raise Error, "#{@path} pins a url that is no tarball of a release of Ruby: #{url}"
  end

  def move_to(release, revision)
    header = File.readlines(@path).take_while { |line| line.start_with?("#") }
    record = { "revision" => revision, "url" => release.url, "sha256" => release.sha256 }
    File.write(@path, header.join + YAML.dump(record).delete_prefix("---\n"))
  end
end
