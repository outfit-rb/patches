# frozen_string_literal: true

require_relative "test_helper"

# The patch that lets a program that embeds Ruby say where libruby is,
# shown on this computer: the lines of runtime_libruby_path that take the
# path the program named, compiled into an extension against this Ruby
# with stand-ins for dladdr and for Ruby's realpath function, as the patch
# makes them. The stand-in for realpath answers from folders kept in the
# harness's memory, with a Linux program's paths, so that the patch's
# lines answer the same on every system, Windows included, where a path
# begins with a drive letter. The layout is an Android app's: its files
# folder, /app/link, is a link to /app/real, and its libruby is a link to
# the folder of native libraries.
class EmbedLibrubyPathTest < Minitest::Test
  include CompiledC

  # The patch gives back the path the program named with its folder's real
  # path, as the path dladdr gives Ruby is real, so that the load path,
  # which Ruby builds from it, and RbConfig, whose paths come from the
  # real path of the file that require loaded, hold one folder. The file's
  # name stays: a link to the native libraries, which have no lib/ruby
  # beside them. A path with no folder to resolve, or with a folder that
  # doesn't exist, stays as named.
  def test_a_folder_that_a_link_leads_to_is_named_by_its_real_path_and_the_file_by_its_own_name
    patched = Patch.load("ruby-embed-libruby-path").apply_to("ruby.c", RETURN_LINES)

    assert_equal ["/app/real/lib/libruby.so", "/app/real/lib/libruby.so", "libruby.so", "/libruby.so", "/app/link/gone/libruby.so"],
      compile_and_run("embedded", format(HARNESS, lines: patched), SCRIPT).lines(chomp: true)
  end

  # runtime_libruby_path's lines up to where it asks dladdr.
  RETURN_LINES = "    VALUE fname, path;\n    const void* addr = (void *)(VALUE)expand_include_path;\n\n" \
    "    if (!dladdr((void *)addr, &dli)) {\n        return rb_str_new(0, 0);\n    }\n"

  # The function in an extension of this Ruby's, with +lines+ in it, and
  # stand-ins for ruby.c's expand_include_path, for dladdr, and for
  # file.c's rb_check_realpath, which an extension can't call.
  HARNESS = <<~C
    #include <ruby.h>
    #include <ruby/encoding.h>
    #include <string.h>
    typedef struct { const char *dli_fname; } Dl_info;
    const char *ruby_embed_libruby_path;
    static VALUE expand_include_path(VALUE path) { return path; }
    static int dladdr(const void *address, Dl_info *info) { (void)address; info->dli_fname = "/dladdr/libruby.so"; return 1; }

    static const char *const folders[] = { "/app/real", "/app/real/lib" };

    /* The folder with the link /app/link in it made real, or nil where the folder doesn't exist. */
    static VALUE
    rb_check_realpath(VALUE basedir, VALUE path, rb_encoding *enc)
    {
        const char *name = StringValueCStr(path);
        VALUE real = strncmp(name, "/app/link", 9) ? rb_str_dup(path) : rb_str_plus(rb_str_new_cstr("/app/real"), rb_str_new_cstr(name + 9));
        size_t folder;
        (void)basedir;
        (void)enc;
        for (folder = 0; folder < sizeof(folders) / sizeof(folders[0]); folder++) {
            if (!strcmp(RSTRING_PTR(real), folders[folder])) return real;
        }
        return Qnil;
    }

    static VALUE
    runtime_libruby_path(void)
    {
        Dl_info dli;
    %<lines>s
        return rb_str_new_cstr(dli.dli_fname);
    }
    static VALUE
    libruby_path(VALUE self, VALUE embedded)
    {
        (void)self;
        ruby_embed_libruby_path = StringValueCStr(embedded);
        return runtime_libruby_path();
    }
    void
    Init_embedded(void)
    {
        rb_define_global_function("libruby_path", libruby_path, 1);
    }
  C

  SCRIPT = <<~RUBY
    require %<extension>s
    ["/app/link/lib/libruby.so", "/app/real/lib/libruby.so", "libruby.so", "/libruby.so", "/app/link/gone/libruby.so"].each { |path| puts libruby_path(path) }
  RUBY
end
