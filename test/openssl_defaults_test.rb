# frozen_string_literal: true

require_relative "test_helper"

# The patch to OpenSSL's source that changes where it finds its default
# CA certificates, shown on this computer: the lines of OpenSSL's own
# file it changes, compiled into an extension against this Ruby, as
# OpenSSL has them and as the patch makes them.
class OpenSSLDefaultsTest < Minitest::Test
  include CompiledC

  LINE = "openssl/3.5"

  # Where computers keep their CA certificates, in the order the patch
  # looks: files, then folders.
  SYSTEM_FILES = %w[/etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt /etc/ssl/ca-bundle.pem /etc/ssl/cert.pem].freeze
  SYSTEM_FOLDERS = %w[/etc/ssl/certs /etc/pki/tls/certs].freeze

  # Unpatched, OpenSSL's default file and folder are the ones compiled
  # into it. With the patch, each is the first of the computer's that
  # this process can read, and the compiled-in one where it can read
  # none.
  def test_the_default_file_and_folder_are_the_computer_s_own
    patched = Patch.load("system-default-cert-paths", line: LINE).apply_to("crypto/x509/x509_def.c", DEFAULTS_LINES)
    file = SYSTEM_FILES.find { |path| File.readable?(path) } || "/usr/local/ssl/cert.pem"
    folder = SYSTEM_FOLDERS.find { |path| File.readable?(path) } || "/usr/local/ssl/certs"

    assert_equal %(["/usr/local/ssl/cert.pem", "/usr/local/ssl/certs"]\n), compile_and_run("defaults", defaults_harness(DEFAULTS_LINES), DEFAULTS_SCRIPT)
    assert_equal "#{[file, folder].inspect}\n", compile_and_run("defaults", defaults_harness(patched), DEFAULTS_SCRIPT)
  end

  # DEFAULTS_HARNESS with +lines+, less their includes of OpenSSL's
  # internal headers, which only OpenSSL's source has.
  private def defaults_harness(lines)
    format(DEFAULTS_HARNESS, lines: lines.gsub(%r{^#include "internal/.*\n}, ""))
  end

  # x509_def.c's includes, and its functions that answer the default
  # folder and file, as OpenSSL writes them.
  DEFAULTS_LINES = <<~C
    #include <stdio.h>
    #include "internal/e_os.h"
    #include "internal/cryptlib.h"

    const char *X509_get_default_cert_dir(void)
    {
    #if defined(_WIN32)
        RUN_ONCE(&openssldir_setup_init, do_openssldir_setup);
        return x509_cert_dirptr;
    #else
        return X509_CERT_DIR;
    #endif
    }

    const char *X509_get_default_cert_file(void)
    {
    #if defined(_WIN32)
        RUN_ONCE(&openssldir_setup_init, do_openssldir_setup);
        return x509_cert_fileptr;
    #else
        return X509_CERT_FILE;
    #endif
    }
  C

  # The functions in an extension of this Ruby's, with the compiled-in
  # paths of an OpenSSL whose folder is /usr/local/ssl, and with the code
  # for Unix on every computer.
  DEFAULTS_HARNESS = <<~C
    #include <ruby.h>
    #undef _WIN32
    #define X509_CERT_DIR "/usr/local/ssl/certs"
    #define X509_CERT_FILE "/usr/local/ssl/cert.pem"
    %<lines>s
    static VALUE
    defaults(VALUE self)
    {
        (void)self;
        return rb_ary_new_from_args(2, rb_str_new_cstr(X509_get_default_cert_file()), rb_str_new_cstr(X509_get_default_cert_dir()));
    }
    void Init_defaults(void) { rb_define_global_function("defaults", defaults, 0); }
  C

  DEFAULTS_SCRIPT = "require %<extension>s\np defaults\n"
end
