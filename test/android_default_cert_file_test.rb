# frozen_string_literal: true

require_relative "test_helper"

# The patch that has the Android ruby's openssl extension hand OpenSSL
# the file in SSL_CERT_FILE and the folder in SSL_CERT_DIR, which OpenSSL
# itself won't read in an Android app, shown on this computer: the C file
# it adds, compiled into an extension against this Ruby with stand-ins for
# the OpenSSL functions the linker's --wrap sends there.
class AndroidDefaultCertFileTest < Minitest::Test
  include CompiledC

  FILE = "ext/openssl/default_cert_file.c"

  # With a variable set and not empty, OpenSSL's default file or folder
  # is the one it names; otherwise it is OpenSSL's own.
  def test_the_default_file_and_folder_are_those_the_variables_name
    out = compile_and_run("wrapped", format(HARNESS, lines: Patch.load("openssl-android-default-cert-file").added(FILE)), SCRIPT)

    assert_equal <<~OUT, out
      ["/usr/local/ssl/cert.pem", "/usr/local/ssl/certs"]
      ["/app/cert.pem", "/usr/local/ssl/certs"]
      ["/usr/local/ssl/cert.pem", "/app/certs"]
      ["/usr/local/ssl/cert.pem", "/usr/local/ssl/certs"]
    OUT
  end

  # The added file in an extension of this Ruby's, with OpenSSL's own
  # default file and folder those of an OpenSSL whose folder is
  # /usr/local/ssl.
  HARNESS = <<~C
    #include <ruby.h>
    %<lines>s
    const char *__real_X509_get_default_cert_file(void) { return "/usr/local/ssl/cert.pem"; }
    const char *__real_X509_get_default_cert_dir(void) { return "/usr/local/ssl/certs"; }
    static VALUE
    defaults(VALUE self)
    {
        (void)self;
        return rb_ary_new_from_args(2, rb_str_new_cstr(__wrap_X509_get_default_cert_file()), rb_str_new_cstr(__wrap_X509_get_default_cert_dir()));
    }
    void Init_wrapped(void) { rb_define_global_function("defaults", defaults, 0); }
  C

  SCRIPT = <<~RUBY
    require %<extension>s
    ENV.delete("SSL_CERT_FILE")
    ENV.delete("SSL_CERT_DIR")
    p defaults
    ENV["SSL_CERT_FILE"] = "/app/cert.pem"
    p defaults
    ENV["SSL_CERT_FILE"] = nil
    ENV["SSL_CERT_DIR"] = "/app/certs"
    p defaults
    ENV["SSL_CERT_DIR"] = ""
    p defaults
  RUBY
end
