# frozen_string_literal: true

require "digest"
require "net/http"
require "uri"

module Download
  class Error < StandardError; end

  def self.pinned(url, sha256, path)
    file(url, path) unless File.file?(path) && Digest::SHA256.file(path).hexdigest == sha256
    actual = Digest::SHA256.file(path).hexdigest
    raise Error, "#{url} has SHA-256 #{actual}, not #{sha256}" unless actual == sha256

    path
  end

  def self.file(url, path, redirects: 5)
    warn "Downloading #{url}" if redirects == 5
    uri = URI(url)
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 30, read_timeout: 120) do |http|
      http.request_get(uri) do |response|
        case response
        when Net::HTTPRedirection
          raise Error, "too many redirects for #{url}" if redirects.zero?

          return file(response["location"], path, redirects: redirects - 1)
        when Net::HTTPSuccess
          File.open(path, "wb") { |out| response.read_body { |chunk| out.write(chunk) } }
        else
          raise Error, "#{url} answered #{response.code}"
        end
      end
    end
    path
  end
end
