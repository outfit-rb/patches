# frozen_string_literal: true

module Tarball
  class Error < StandardError; end

  def self.unpack(path, destination)
    # tar reads the archive from standard input, since GNU tar takes the
    # colon after a Windows drive letter in an archive's name as the end
    # of a remote host's name, and bsdtar has no option to refuse that.
    system("tar", "-xzf", "-", "-C", destination, "--strip-components=1", in: path) or
      raise Error, "tar couldn't unpack #{path} into #{destination}"
    destination
  end
end
