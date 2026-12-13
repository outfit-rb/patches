# frozen_string_literal: true

require_relative "test_helper"

# The patch that has a load-relative ruby on Linux take its prefix from a
# path the program was started by, where libruby's path gives a prefix
# that contains none of Ruby's library, shown on this computer: the end of
# runtime_libruby_path, compiled into an extension against this Ruby with
# the functions the patch adds, as Ruby has it and as the patch makes it.
# Stand-ins give AT_EXECFN, AT_SECURE, argv[0], and the program that
# /proc/self/exe leads to, and the files are a layout in a temporary folder:
# an Android app's, with the program and libruby in native/, and lib/ruby
# beside root/bin/ruby, a link to the program; and make install's.
class ExecutedPathTest < Minitest::Test
  include CompiledC

  def setup
    skip "the rubies the patch is for are built on macOS and Linux" if Gem.win_platform?
  end

  # Unpatched, the prefix comes from libruby's path in every launch. With
  # the patch, a launch by the link, by a link to it in another folder, by
  # a #! script whose interpreter is the link, or by a relative path from
  # the folder the program started in takes it from the link; a process
  # with AT_SECURE, a libruby whose prefix contains the library, and a path
  # that leads to another program keep libruby's.
  def test_a_program_apart_from_its_library_takes_its_prefix_from_a_path_it_was_started_by
    patch = Patch.load("ruby-executed-path-prefix")
    definitions = patch.added("ruby.c", containing: "executed_path_for_prefix(VALUE libruby)")
    patched = patch.apply_to("ruby.c", RETURN_LINES)

    assert_equal ["native/libruby.so"] * 4 + ["install/lib/libruby.so"] + ["native/libruby.so"] * 2,
      compile_and_run("executed", format(HARNESS, definitions:, lines: RETURN_LINES), SCRIPT).lines(chomp: true)
    assert_equal ["root/bin/ruby"] * 3 + ["native/libruby.so", "install/lib/libruby.so", "native/libruby.so", "root/bin/ruby"],
      compile_and_run("executed", format(HARNESS, definitions:, lines: patched), SCRIPT).lines(chomp: true)
  end

  # runtime_libruby_path's last lines, once it has libruby's path.
  RETURN_LINES = "    rb_str_resize(fname, 0);\n    return path;\n"

  # The added functions, and the lines, in an extension of this Ruby's.
  # start(execfn) stands for ruby_sysinit in the current folder, and
  # libruby_path(libruby, execfn, argv0, program, secure) for
  # runtime_libruby_path, with libruby as dladdr gives it.
  HARNESS = <<~C
    #include <ruby.h>
    #include <stdlib.h>
    #include <string.h>
    #include <sys/param.h>
    #include <sys/stat.h>
    #include <unistd.h>
    #define LOAD_RELATIVE 1
    #define USE_EXECUTED_PATH 1
    #define AT_EXECFN 31
    #define AT_SECURE 23
    static const char *executed, *program;
    static int secure;
    static struct { int argc; char **argv; } origarg;
    static const char ruby_initial_load_paths[] = "/lib/ruby/site_ruby/4.1.0\\0/lib/ruby/4.1.0\\0";
    static unsigned long auxiliary(unsigned long type) { return type == AT_EXECFN ? (unsigned long)executed : type == AT_SECURE ? (unsigned long)secure : 0; }
    #define getauxval auxiliary
    static int status_of(const char *path, struct stat *st) { return stat(strcmp(path, "/proc/self/exe") ? path : program, st); }
    #define stat(path, st) status_of(path, st)
    %<definitions>s
    static VALUE
    start(VALUE self, VALUE execfn)
    {
        (void)self;
        executed = StringValueCStr(execfn);
        remember_start_folder();
        return Qnil;
    }
    static VALUE
    libruby_path(VALUE self, VALUE libruby, VALUE execfn, VALUE argv0, VALUE exe, VALUE secured)
    {
        VALUE fname = rb_str_new(0, 0), path = rb_str_dup(libruby);
        char *arguments[1];
        (void)self;
        executed = NIL_P(execfn) ? NULL : StringValueCStr(execfn);
        arguments[0] = NIL_P(argv0) ? NULL : StringValueCStr(argv0);
        origarg.argc = NIL_P(argv0) ? 0 : 1;
        origarg.argv = arguments;
        program = StringValueCStr(exe);
        secure = RTEST(secured);
    %<lines>s
    }
    void
    Init_executed(void)
    {
        rb_define_global_function("start", start, 1);
        rb_define_global_function("libruby_path", libruby_path, 5);
    }
  C

  SCRIPT = <<~RUBY
    require %<extension>s
    require "fileutils"
    require "tmpdir"
    Dir.mktmpdir do |dir|
      dir = File.realpath(dir)
      native, root, other, install = %%w[native root other install].map { |each| File.join(dir, each) }
      FileUtils.mkdir_p([native, "\#{root}/bin", "\#{root}/lib/ruby/4.1.0", other, "\#{install}/bin", "\#{install}/lib/ruby/4.1.0"])
      FileUtils.touch(["\#{native}/librubyexe.so", "\#{native}/libruby.so", "\#{dir}/script", "\#{install}/bin/ruby", "\#{install}/lib/libruby.so"])
      File.symlink("../../native/librubyexe.so", "\#{root}/bin/ruby")
      File.symlink("\#{root}/bin/ruby", "\#{other}/ruby")
      program = "\#{native}/librubyexe.so"
      libruby = "\#{native}/libruby.so"
      show = ->(path) { puts path.delete_prefix("\#{dir}/") }
      show[libruby_path(libruby, "\#{root}/bin/ruby", "\#{root}/bin/ruby", program, false)]
      show[libruby_path(libruby, "\#{other}/ruby", "ruby", program, false)]
      show[libruby_path(libruby, "\#{dir}/script", "\#{root}/bin/ruby", program, false)]
      show[libruby_path(libruby, "\#{root}/bin/ruby", nil, program, true)]
      show[libruby_path("\#{install}/lib/libruby.so", "\#{root}/bin/ruby", nil, "\#{install}/bin/ruby", false)]
      show[libruby_path(libruby, "\#{install}/bin/ruby", nil, program, false)]
      Dir.chdir("\#{root}/bin") { start("./ruby") }
      show[libruby_path(libruby, "./ruby", nil, program, false)]
    end
  RUBY
end
