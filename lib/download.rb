# frozen_string_literal: true

require "digest"
require "net/http"
require "uri"

module Download
  class Error < StandardError; end

  # A server's answer that it has no file at a URL.
  class Missing < Error; end
  private_constant :Missing

  REDIRECTS = 5
  private_constant :REDIRECTS

  def self.pinned(url, sha256, path)
    file(url, path) unless File.file?(path) && Digest::SHA256.file(path).hexdigest == sha256
    actual = Digest::SHA256.file(path).hexdigest
    raise Error, "#{url} has SHA-256 #{actual}, not #{sha256}" unless actual == sha256

    path
  end

  def self.file(url, path)
    warn "Downloading #{url}"
    request(Net::HTTP::Get, url) do |response|
      File.open(path, "wb") { |out| response.read_body { |chunk| out.write(chunk) } }
    end
    path
  end

  def self.served?(url)
    warn "Asking whether #{url} can be downloaded"
    request(Net::HTTP::Head, url) { true }
  rescue Missing
    false
  end

  def self.request(verb, url, redirects = REDIRECTS, &read)
    uri = URI(url)
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 30, read_timeout: 120) do |http|
      http.request(verb.new(uri)) do |response|
        case response
        when Net::HTTPRedirection
          raise Error, "too many redirects for #{url}" if redirects.zero?

          return request(verb, response["location"], redirects - 1, &read)
        when Net::HTTPSuccess then return read.call(response)
        when Net::HTTPNotFound then raise Missing, "#{url} answered 404"
        else raise Error, "#{url} answered #{response.code}"
        end
      end
    end
  end
  private_class_method :request
end
