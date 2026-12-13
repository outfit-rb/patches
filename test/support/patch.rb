# frozen_string_literal: true

# One patch of this repository, read for a test: the hunks it makes to
# each file, so that a test can make a patch's change to a few lines of
# C, or take the C a patch adds, and compile them.
class Patch
  # The folder of each line of Ruby's patches.
  ROOT = File.expand_path("../..", __dir__)

  # Each hunk of a file: its lines, each a mark (" ", "-", or "+") and
  # the line's text with its newline.
  Hunk = Data.define(:lines)

  # The patch +name+ of the Ruby line +line+.
  def self.load(name, line: "4.1")
    new(File.read(File.join(ROOT, line, "#{name}.patch")))
  end

  def initialize(text)
    @hunks = Hash.new { |hash, file| hash[file] = [] }
    file = nil
    hunk = nil
    text.each_line do |line|
      if line.start_with?("+++ b/")
        file = line.delete_prefix("+++ b/").chomp
      elsif line.start_with?("@@ ")
        hunk = Hunk.new(lines: [])
        @hunks[file] << hunk
      elsif hunk && line.match?(/\A[ +-]/) && !line.start_with?("--- ", "+++ ")
        hunk.lines << [line[0], line[1..]]
      end
    end
  end

  # +text+, a few of +file+'s lines, with each of the patch's hunks to
  # +file+ made where the lines it changes stand in +text+: its changed
  # lines with as many of the lines around them as +text+ holds too.
  # Raises when no hunk's lines are in +text+.
  def apply_to(file, text)
    made = @hunks.fetch(file).reduce(text) { |result, hunk| change(result, hunk) || result }
    raise "#{file}'s lines are not in the text" if made == text

    made
  end

  # What the patch adds to +file+, its added lines in order; with
  # +containing+, only the lines of the hunks that add that text.
  def added(file, containing: "")
    @hunks.fetch(file).map { |hunk| hunk.lines.filter_map { |mark, line| line if mark == "+" }.join }.select { |text| text.include?(containing) }.join
  end

  private def change(text, hunk)
    marks = hunk.lines.map(&:first)
    first = marks.index { |mark| mark != " " }
    last = marks.rindex { |mark| mark != " " }
    contexts(first, last, hunk.lines.size).each do |from, to|
      lines = hunk.lines[from..to]
      old = lines.filter_map { |mark, line| line if mark != "+" }.join
      new = lines.filter_map { |mark, line| line if mark != "-" }.join
      next if old.empty? || text.scan(old).size != 1

      return text.sub(old) { new }
    end
    nil
  end

  # The spans of a hunk's lines from +first+ to +last+ changed line, with
  # the most lines of context around them first.
  private def contexts(first, last, size)
    spans = (0..first).flat_map { |before| (0...(size - last)).map { |after| [first - before, last + after] } }
    spans.sort_by { |from, to| from - to }
  end
end
