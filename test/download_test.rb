# frozen_string_literal: true

require "tmpdir"
require_relative "support/server"
require_relative "test_helper"
require_relative "../lib/download"

# Downloads, and the question whether a server has a file, asked of a
# server on this computer.
class DownloadTest < Minitest::Test
  def setup
    @server = Server.new({ "/moved" => :"/file", "/file" => "bytes", "/loop" => :"/loop" }, broken: ["/down"])
  end

  def teardown
    @server.stop
  end

  def test_file_follows_a_redirect_and_says_what_it_downloads_once
    Dir.mktmpdir do |folder|
      path = File.join(folder, "file")

      assert_output("", "Downloading #{@server.url('/moved')}\n") { assert_equal path, Download.file(@server.url("/moved"), path) }
      assert_equal "bytes", File.read(path)
    end
  end

  def test_file_fails_on_an_error_and_on_redirects_without_end
    assert_equal "#{@server.url('/gone')} answered 404", failure { Download.file(@server.url("/gone"), "unwritten") }
    assert_equal "too many redirects for #{@server.url('/loop')}", failure { Download.file(@server.url("/loop"), "unwritten") }
  end

  def test_served_asks_by_a_head_request_and_says_so_first
    served = nil

    assert_output("", "Asking whether #{@server.url('/moved')} can be downloaded\n") { served = Download.served?(@server.url("/moved")) }
    assert served
    assert_equal ["HEAD /moved", "HEAD /file"], @server.asked
  end

  def test_a_file_the_server_does_not_have_is_not_served
    capture_io { refute Download.served?(@server.url("/gone")) }
  end

  def test_served_fails_when_the_server_cannot_say
    assert_equal "#{@server.url('/down')} answered 503", failure { Download.served?(@server.url("/down")) }
  end

  private def failure(&) = capture_io { return assert_raises(Download::Error, &).message }
end
