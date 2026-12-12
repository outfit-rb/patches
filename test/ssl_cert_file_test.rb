# frozen_string_literal: true

require_relative "test_helper"

# The patch that lets a program that embeds Ruby name the CA certificate
# file the openssl extension's OpenSSL trusts by default, shown on this
# computer: the lines of the extension it changes, compiled into an
# extension against this Ruby with stand-ins for OpenSSL that record each
# call, as Ruby has them and as the patch makes them, with
# ruby_embed_ssl_cert_file as the patch defines it in ruby.c.
class SslCertFileTest < Minitest::Test
  include CompiledC

  PATCH = "ruby-embed-ssl-cert-file"

  # Unpatched, OpenSSL::X509::Store#set_default_paths has OpenSSL load its
  # default certificate file, folder, and store. With the patch and a file
  # named, the store loads that file in place of the default one, and
  # still looks up the default folder, as X509_STORE_set_default_paths
  # does; with none named, it does as unpatched Ruby does.
  def test_set_default_paths_loads_the_named_file_in_place_of_the_default_one
    patch = Patch.load(PATCH)
    patched = patch.apply_to("ext/openssl/ossl_x509store.c", SET_DEFAULT_PATHS_LINES)
    definition = patch.added("ruby.c")

    assert_equal %(["set default paths"]\n["set default paths"]\n),
      compile_and_run("paths", format(PATHS_HARNESS, definition: "const char *ruby_embed_ssl_cert_file;", lines: SET_DEFAULT_PATHS_LINES), PATHS_SCRIPT)
    assert_equal %(["set default paths"]\n["add file lookup", "load /app/ruby/cert.pem as PEM", "add folder lookup", "add the default folder", "clear errors"]\n),
      compile_and_run("paths", format(PATHS_HARNESS, definition:, lines: patched), PATHS_SCRIPT)
  end

  # Unpatched, OpenSSL::X509::DEFAULT_CERT_FILE is OpenSSL's default file.
  # With the patch and a file named, it is that file.
  def test_default_cert_file_is_the_named_file
    patched = Patch.load(PATCH).apply_to("ext/openssl/ossl_x509.c", DEFAULT_CERT_FILE_LINES)

    assert_equal %("/usr/local/ssl/cert.pem"\n"/usr/local/ssl/cert.pem"\n),
      compile_and_run("defaults", format(DEFAULTS_HARNESS, lines: DEFAULT_CERT_FILE_LINES), DEFAULTS_SCRIPT)
    assert_equal %("/usr/local/ssl/cert.pem"\n"/app/ruby/cert.pem"\n),
      compile_and_run("defaults", format(DEFAULTS_HARNESS, lines: patched), DEFAULTS_SCRIPT)
  end

  # ossl_x509store_set_default_paths, as ossl_x509store.c has it.
  SET_DEFAULT_PATHS_LINES = <<~C
    static VALUE
    ossl_x509store_set_default_paths(VALUE self)
    {
        X509_STORE *store;

        GetX509Store(self, store);
        if (X509_STORE_set_default_paths(store) != 1)
            ossl_raise(eX509StoreError, "X509_STORE_set_default_paths");

        return Qnil;
    }
  C

  # The function in an extension of this Ruby's, with stand-ins for the
  # OpenSSL functions and macros it calls, and for the extension's own
  # helpers, that record each call in order and succeed.
  PATHS_HARNESS = <<~C
    #include <ruby.h>
    typedef struct { int kind; } X509_LOOKUP_METHOD;
    typedef struct { const X509_LOOKUP_METHOD *method; } X509_LOOKUP;
    typedef struct { X509_LOOKUP lookup; } X509_STORE;
    #define X509_FILETYPE_PEM 1
    #define X509_FILETYPE_DEFAULT 3
    static VALUE calls, eX509StoreError;
    static X509_STORE the_store;
    static const X509_LOOKUP_METHOD file_method = {1}, folder_method = {2};
    static void record(VALUE call) { rb_ary_push(calls, call); }
    static const X509_LOOKUP_METHOD *X509_LOOKUP_file(void) { return &file_method; }
    static const X509_LOOKUP_METHOD *X509_LOOKUP_hash_dir(void) { return &folder_method; }
    static X509_LOOKUP *
    X509_STORE_add_lookup(X509_STORE *store, const X509_LOOKUP_METHOD *method)
    {
        record(rb_str_new_cstr(method == &file_method ? "add file lookup" : "add folder lookup"));
        store->lookup.method = method;
        return &store->lookup;
    }
    static int
    X509_LOOKUP_load_file(X509_LOOKUP *lookup, const char *file, long type)
    {
        (void)lookup;
        record(rb_sprintf("load %%s as %%s", file ? file : "the default file", type == X509_FILETYPE_PEM ? "PEM" : "default"));
        return 1;
    }
    static int
    X509_LOOKUP_add_dir(X509_LOOKUP *lookup, const char *folder, long type)
    {
        (void)lookup;
        record(rb_str_new_cstr(!folder && type == X509_FILETYPE_DEFAULT ? "add the default folder" : "add another folder"));
        return 1;
    }
    static int X509_STORE_set_default_paths(X509_STORE *store) { (void)store; record(rb_str_new_cstr("set default paths")); return 1; }
    static void ossl_clear_error(void) { record(rb_str_new_cstr("clear errors")); }
    #define ossl_raise(klass, message) rb_raise(rb_eRuntimeError, "%%s", (message))
    #define GetX509Store(obj, st) ((void)(obj), (st) = &the_store)
    %<definition>s
    %<lines>s
    static VALUE
    paths(VALUE self, VALUE file)
    {
        calls = rb_ary_new();
        ruby_embed_ssl_cert_file = NIL_P(file) ? NULL : StringValueCStr(file);
        ossl_x509store_set_default_paths(self);
        ruby_embed_ssl_cert_file = NULL;
        return calls;
    }
    void
    Init_paths(void)
    {
        rb_gc_register_address(&calls);
        rb_define_global_function("default_paths", paths, 1);
    }
  C

  PATHS_SCRIPT = <<~RUBY
    require %<extension>s
    p default_paths(nil)
    p default_paths("/app/ruby/cert.pem")
  RUBY

  # Init_ossl_x509's definition of OpenSSL::X509::DEFAULT_CERT_FILE.
  DEFAULT_CERT_FILE_LINES = "    DefX509Default(CERT_FILE, cert_file);\n"

  # The definition in an extension of this Ruby's, under a new module for
  # each call, with a stand-in for OpenSSL's default file.
  DEFAULTS_HARNESS = <<~C
    #include <ruby.h>
    static VALUE mX509;
    static const char *X509_get_default_cert_file(void) { return "/usr/local/ssl/cert.pem"; }
    #define DefX509Default(x,i) \\
        rb_define_const(mX509, "DEFAULT_" #x, rb_obj_freeze(rb_str_new_cstr(X509_get_default_##i())))
    const char *ruby_embed_ssl_cert_file;
    static VALUE
    define(VALUE self, VALUE file)
    {
        (void)self;
        ruby_embed_ssl_cert_file = NIL_P(file) ? NULL : StringValueCStr(file);
        mX509 = rb_module_new();
    %<lines>s
        ruby_embed_ssl_cert_file = NULL;
        return rb_const_get(mX509, rb_intern("DEFAULT_CERT_FILE"));
    }
    void
    Init_defaults(void)
    {
        rb_gc_register_address(&mX509);
        rb_define_global_function("default_cert_file", define, 1);
    }
  C

  DEFAULTS_SCRIPT = <<~RUBY
    require %<extension>s
    p default_cert_file(nil)
    p default_cert_file("/app/ruby/cert.pem")
  RUBY
end
