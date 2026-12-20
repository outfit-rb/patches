# frozen_string_literal: true

require "fileutils"
require "yaml"

class MasterLine
  class Error < StandardError; end

  LINE = /\A\d+\.\d+\z/

  # Files a new line takes from the newest one. Its release and its record
  # are its own, and none exists on the day it is made.
  COPIED = %w[*.patch series.yml].freeze

  def self.place(record, root: Dir.pwd)
    new(root).place(record)
  end

  def initialize(root)
    @root = root
  end

  def place(record)
    version = YAML.safe_load_file(record).fetch("version").to_s
    line = version[/\A\d+\.\d+(?=\.)/] or raise Error, "Ruby's master is #{version}, which is of no line"
    make(line) unless File.directory?(folder(line))
    FileUtils.rm_f(Dir.glob(File.join(@root, "[0-9]*.[0-9]*", "master.yml")))
    FileUtils.mv(record, File.join(folder(line), "master.yml"))
    line
  end

  private def make(line)
    newest = lines.max_by { |each| each.split(".").map(&:to_i) } or raise Error, "Ruby's master is of #{line}, and there is no line to make its folder from"
    FileUtils.mkdir_p(folder(line))
    FileUtils.cp(Dir.glob(COPIED, base: folder(newest)).map { |file| File.join(folder(newest), file) }, folder(line))
  end

  private def lines = Dir.children(@root).grep(LINE).select { |each| File.directory?(folder(each)) }

  private def folder(line) = File.join(@root, line)
end
