# frozen_string_literal: true

require "socket"

# An HTTP server on the loopback interface, in place of Ruby's: it answers
# each path of +files+ with its text, or by a redirect when that is a
# Symbol naming another path, each path of +broken+ with 503, and every
# other path with 404. +asked+ lists the method and path of each request.
class Server
  attr_reader :asked

  def initialize(files, broken: [])
    @files = files
    @broken = broken
    @asked = []
    @server = TCPServer.new("127.0.0.1", 0)
    @thread = Thread.new { loop { answer(@server.accept) } }
  end

  def url(path) = "http://127.0.0.1:#{@server.addr[1]}#{path}"

  def stop
    @thread.kill
    @server.close
  end

  private def answer(client)
    verb, path = client.gets.split
    nil until client.gets == "\r\n"
    @asked << "#{verb} #{path}"
    status, header, body = response(path)
    client.write("HTTP/1.1 #{status} X\r\n#{header}Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body unless verb == 'HEAD'}")
  ensure
    client.close
  end

  private def response(path)
    return [503, "", "no"] if @broken.include?(path)

    case (file = @files[path])
    when nil then [404, "", "no"]
    when Symbol then [302, "Location: #{url(file.to_s)}\r\n", ""]
    else [200, "", file]
    end
  end
end
