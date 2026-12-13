# frozen_string_literal: true

require "json"
require "open3"
require "rbconfig"
require "yaml"
require_relative "test_helper"

# The patches that have openssl.rb tell OpenSSL where a ruby's CA
# certificates are before it loads openssl.so, shown on this computer:
# the lines each patch adds, run in another Ruby process with a given
# environment, in a ruby at /app/ruby whose files are only those named,
# and the variables they leave.
class OpenSSLRbTest < Minitest::Test
  FILE = "ext/openssl/lib/openssl.rb"

  # openssl.rb's lines around its require of the extension.
  LINES = "=end\n\nrequire 'openssl.so'\n\nrequire_relative 'openssl/bn'\n"

  # The variables OpenSSL reads its default CA certificates from.
  VARIABLES = %w[SSL_CERT_FILE SSL_CERT_DIR].freeze

  # Where a ruby at /app/ruby keeps its CA certificates on macOS and
  # Linux, as File.expand_path gives it, on Windows with the drive, and
  # on Windows.
  BUNDLE = File.expand_path("/app/ruby/libexec/cert.pem")
  WINDOWS_BUNDLE = "/app/ruby/lib/ruby/4.1.0/etc/ssl/cert.pem"

  # On iOS, the ruby's file unless a variable names another, whatever
  # files the computer has (BUNDLE_ONLY).
  def test_on_ios_the_ruby_s_file_unless_a_variable_names_another
    the_ruby_s_file_unless_a_variable_names_another("openssl-bundled-cert-file", BUNDLE)
  end
  
  def test_on_windows_the_file_in_ruby_s_library_unless_a_variable_names_another
    the_ruby_s_file_unless_a_variable_names_another("openssl-windows-bundled-cert-file", WINDOWS_BUNDLE)
  end
  
  private def the_ruby_s_file_unless_a_variable_names_another(patch, bundle)
    computer = [bundle, "/etc/ssl/certs/ca-certificates.crt", "/etc/ssl/cert.pem"]
  
    assert_equal({ "SSL_CERT_FILE" => bundle }, run_added(patch, {}, files: computer))
    assert_equal({ "SSL_CERT_FILE" => bundle }, run_added(patch, { "SSL_CERT_FILE" => "", "SSL_CERT_DIR" => "" }, files: computer))
    assert_equal({ "SSL_CERT_FILE" => "/etc/mine.pem" }, run_added(patch, { "SSL_CERT_FILE" => "/etc/mine.pem" }, files: computer))
    assert_equal({ "SSL_CERT_DIR" => "/etc/certs" }, run_added(patch, { "SSL_CERT_DIR" => "/etc/certs" }, files: computer))
    assert_empty run_added(patch, {}, files: [])
  end

  # Only where the computer has none of the files OpenSSL looks for, the
  # environment holds none, and the ruby has its file.
  def test_the_ruby_s_file_only_where_the_computer_has_none
    patch = "openssl-bundled-cert-file-fallback"

    assert_equal({ "SSL_CERT_FILE" => BUNDLE }, run_added(patch, {}, files: [BUNDLE]))
    assert_equal({ "SSL_CERT_FILE" => BUNDLE }, run_added(patch, { "SSL_CERT_FILE" => "", "SSL_CERT_DIR" => "" }, files: [BUNDLE]))
    assert_empty run_added(patch, {}, files: [BUNDLE, "/etc/pki/tls/certs/ca-bundle.crt"])
    assert_empty run_added(patch, {}, files: [])
    assert_equal({ "SSL_CERT_DIR" => "/etc/certs" }, run_added(patch, { "SSL_CERT_DIR" => "/etc/certs" }, files: [BUNDLE]))
  end

  # The patches to openssl.rb that tell OpenSSL where the ruby's file is.
  CA_PATCHES = %w[openssl-bundled-cert-file openssl-windows-bundled-cert-file openssl-bundled-cert-file-fallback].freeze

  # Platforms whose rubies don't look at the computer's files: an iOS app
  # can't read them, and one in the Simulator would read the Mac's; and
  # Windows keeps none of them.
  BUNDLE_ONLY = %w[ios x64-mingw-ucrt aarch64-mingw-ucrt].freeze

  # Every other platform's OpenSSL looks at the computer's files first,
  # and its openssl.rb falls back on the ruby's file only where the
  # computer has none, so the two always look at the same files.
  def test_every_platform_but_ios_and_windows_trusts_the_computer_s_file_first
    ruby = YAML.safe_load_file(File.join(Patch::ROOT, "4.1", "series.yml"))
    openssl = YAML.safe_load_file(File.join(Patch::ROOT, "openssl", "3.5", "series.yml"))

    ruby.each { |platform, patches| assert_equal 1, (patches & CA_PATCHES).size, platform }
    assert_equal ruby.keys - BUNDLE_ONLY, ruby.select { |_, patches| patches.include?("openssl-bundled-cert-file-fallback") }.keys
    assert_equal ruby.keys - BUNDLE_ONLY, openssl.select { |_, patches| patches.include?("system-default-cert-paths") }.keys
  end

  # So the variables are set before the extension's OpenSSL reads them.
  def test_each_patch_adds_its_lines_just_before_the_require_of_the_extension
    %w[openssl-bundled-cert-file openssl-windows-bundled-cert-file openssl-bundled-cert-file-fallback].each do |name|
      patch = Patch.load(name)

      assert_equal LINES.sub("require 'openssl.so'\n") { "#{patch.added(FILE)}require 'openssl.so'\n" }, patch.apply_to(FILE, LINES), name
    end
  end

  # What the variables of VARIABLES hold, set and not empty, after the
  # lines the patch +name+ adds to openssl.rb run with the environment
  # +env+, where a file exists only if +files+ has it.
  private def run_added(name, env, files: [BUNDLE])
    stand_ins = <<~RUBY
      EXISTING = #{files.inspect}
      File.singleton_class.prepend(Module.new { def exist?(path) = EXISTING.include?(path) })
      def RbConfig.ruby = "/app/ruby/bin/ruby"
      RbConfig::CONFIG["rubylibdir"] = "/app/ruby/lib/ruby/4.1.0"
    RUBY
    report = "puts JSON.generate(#{VARIABLES.inspect}.to_h { |name| [name, ENV[name]] }.reject { |_, value| value.to_s.empty? })"
    script = [stand_ins, Patch.load(name).added(FILE), report].join("\n")
    clean = VARIABLES.to_h { |variable| [variable, nil] }
    out, status = Open3.capture2e(clean.merge(env), RbConfig.ruby, "-rjson", "-rrbconfig", "-e", script)
    assert status.success?, out
    JSON.parse(out)
  end
end
