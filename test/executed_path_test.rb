# frozen_string_literal: true

require_relative "test_helper"

# The patch that has a load-relative ruby on Linux take its prefix from a
# path the program was started by, where libruby's path gives a prefix
# that contains none of Ruby's library, shown on this computer: the end of
# runtime_libruby_path, compiled into an extension against this Ruby with
# the functions the patch adds, as Ruby has it and as the patch makes it.
# Stand-ins give AT_EXECFN, AT_SECURE, argv[0], the program that
# /proc/self/exe leads to, and the current folder. The folders, files, and
# links are a layout in the harness's memory, with a Linux program's
# paths, which the stand-ins of stat, realpath, readlink, and getcwd
# read, so that the patch's calls answer the same on every system,
# Windows included, where a path begins with a drive letter. The layout is
# an Android app's, with the program and libruby in native/, and lib/ruby
# beside root/bin/ruby, a link to the program; and make install's.
class ExecutedPathTest < Minitest::Test
  include CompiledC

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

    harness = ->(lines) { format(HARNESS, definitions:, lines:, layout: LAYOUT.map { |path, kind| layout_entry(path, kind) }.join(",\n")) }

    assert_equal ["native/libruby.so"] * 4 + ["install/lib/libruby.so"] + ["native/libruby.so"] * 2,
      compile_and_run("executed", harness[RETURN_LINES], SCRIPT).lines(chomp: true)
    assert_equal ["root/bin/ruby"] * 3 + ["native/libruby.so", "install/lib/libruby.so", "native/libruby.so", "root/bin/ruby"],
      compile_and_run("executed", harness[patched], SCRIPT).lines(chomp: true)
  end

  # The folders (:dir), files (:file), and links (each with its target)
  # of the layout, by path.
  LAYOUT = {
    "/" => :dir,
    "/script" => :file,
    "/native" => :dir,
    "/native/librubyexe.so" => :file,
    "/native/libruby.so" => :file,
    "/root" => :dir,
    "/root/bin" => :dir,
    "/root/bin/ruby" => "../../native/librubyexe.so",
    "/root/lib" => :dir,
    "/root/lib/ruby" => :dir,
    "/root/lib/ruby/4.1.0" => :dir,
    "/other" => :dir,
    "/other/ruby" => "/root/bin/ruby",
    "/install" => :dir,
    "/install/bin" => :dir,
    "/install/bin/ruby" => :file,
    "/install/lib" => :dir,
    "/install/lib/libruby.so" => :file,
    "/install/lib/ruby" => :dir,
    "/install/lib/ruby/4.1.0" => :dir
  }.freeze

  # One entry of the layout, as a line of the harness's table.
  private def layout_entry(path, kind)
    "    {#{path.dump}, #{kind.is_a?(String) ? kind.dump : 'NULL'}, #{kind == :dir ? 1 : 0}}"
  end

  # runtime_libruby_path's last lines, once it has libruby's path.
  RETURN_LINES = "    rb_str_resize(fname, 0);\n    return path;\n"

  # The added functions, and the lines, in an extension of this Ruby's.
  # start(execfn, folder) stands for ruby_sysinit in folder, and
  # libruby_path(libruby, execfn, argv0, program, secure) for
  # runtime_libruby_path, with libruby as dladdr gives it.
  HARNESS = <<~C
    #include <ruby.h>
    #include <stdint.h>
    #include <stdlib.h>
    #include <string.h>
    #include <sys/param.h>
    #include <sys/stat.h>
    #include <unistd.h>
    #define LOAD_RELATIVE 1
    #define USE_EXECUTED_PATH 1
    #define AT_EXECFN 31
    #define AT_SECURE 23
    #undef stat
    #undef getcwd
    #undef readlink
    static const char *executed, *program;
    static char folder_now[MAXPATHLEN];
    static int secure;
    static struct { int argc; char **argv; } origarg;
    static const char ruby_initial_load_paths[] = "/lib/ruby/site_ruby/4.1.0\0/lib/ruby/4.1.0\0";
    static uintptr_t auxiliary(unsigned long type) { return type == AT_EXECFN ? (uintptr_t)executed : type == AT_SECURE ? (uintptr_t)secure : 0; }
    #define getauxval auxiliary

    static const struct { const char *path, *target; int folder; } layout[] = {
    %<layout>s
    };

    static int
    find(const char *path)
    {
        size_t node;
        for (node = 0; node < sizeof(layout) / sizeof(layout[0]); node++) {
            if (!strcmp(layout[node].path, path)) return (int)node;
        }
        return -1;
    }

    /* The node at path, and its path in real with each link resolved, the
       last one too when follow is set; -1 where there is none. Linux
       follows at most 40 links to resolve a path. A relative path leads
       from /. */
    static int
    resolve(const char *path, int follow, char *real)
    {
        char rest[MAXPATHLEN], next[MAXPATHLEN], part[MAXPATHLEN];
        const char *at = rest;
        char *slash;
        int links = 0, node = find("/");

        snprintf(rest, sizeof(rest), "%%s", path);
        strcpy(real, "/");
        for (;;) {
            int length;
            while (*at == '/') at++;
            if (!*at) return node;
            length = (int)strcspn(at, "/");
            snprintf(part, sizeof(part), "%%.*s", length, at);
            at += length;
            if (!strcmp(part, ".")) continue;
            if (!strcmp(part, "..")) {
                slash = strrchr(real, '/');
                slash[slash == real] = '\0';
                node = find(real);
                continue;
            }
            snprintf(next, sizeof(next), "%%s%%s%%s", real, strcmp(real, "/") ? "/" : "", part);
            node = find(next);
            if (node < 0) return -1;
            if (layout[node].target && (follow || *at)) {
                if (++links > 40) return -1;
                if (*layout[node].target == '/') strcpy(real, "/");
                snprintf(next, sizeof(next), "%%s/%%s", layout[node].target, at);
                snprintf(rest, sizeof(rest), "%%s", next);
                at = rest;
                node = find(real);
                continue;
            }
            strcpy(real, next);
        }
    }

    static int
    status_of(const char *path, struct stat *st)
    {
        char real[MAXPATHLEN];
        int node = resolve(strcmp(path, "/proc/self/exe") ? path : program, 1, real);

        if (node < 0) return -1;
        memset(st, 0, sizeof(*st));
        st->st_dev = 1;
        st->st_ino = (unsigned short)(node + 1);
        st->st_mode = layout[node].folder ? S_IFDIR : S_IFREG;
        return 0;
    }
    static char *
    real_path_of(const char *path, char *resolved)
    {
        return resolve(path, 1, resolved) < 0 ? NULL : resolved;
    }
    static ssize_t
    link_target_of(const char *path, char *target, size_t size)
    {
        char real[MAXPATHLEN];
        int node = resolve(path, 0, real);
        size_t length;

        if (node < 0 || !layout[node].target) return -1;
        length = strlen(layout[node].target);
        if (length > size) length = size;
        memcpy(target, layout[node].target, length);
        return (ssize_t)length;
    }
    static char *
    current_folder(char *buffer, size_t size)
    {
        snprintf(buffer, size, "%%s", folder_now);
        return buffer;
    }
    #define stat(path, st) status_of(path, st)
    #define realpath(path, resolved) real_path_of(path, resolved)
    #define readlink(path, target, size) link_target_of(path, target, size)
    #define getcwd(buffer, size) current_folder(buffer, size)
    %<definitions>s
    static VALUE
    start(VALUE self, VALUE execfn, VALUE folder)
    {
        (void)self;
        executed = StringValueCStr(execfn);
        snprintf(folder_now, sizeof(folder_now), "%%s", StringValueCStr(folder));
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
        rb_define_global_function("start", start, 2);
        rb_define_global_function("libruby_path", libruby_path, 5);
    }
  C

  SCRIPT = <<~RUBY
    require %<extension>s
    show = ->(path) { puts path.delete_prefix("/") }
    show[libruby_path("/native/libruby.so", "/root/bin/ruby", "/root/bin/ruby", "/native/librubyexe.so", false)]
    show[libruby_path("/native/libruby.so", "/other/ruby", "ruby", "/native/librubyexe.so", false)]
    show[libruby_path("/native/libruby.so", "/script", "/root/bin/ruby", "/native/librubyexe.so", false)]
    show[libruby_path("/native/libruby.so", "/root/bin/ruby", nil, "/native/librubyexe.so", true)]
    show[libruby_path("/install/lib/libruby.so", "/root/bin/ruby", nil, "/install/bin/ruby", false)]
    show[libruby_path("/native/libruby.so", "/install/bin/ruby", nil, "/native/librubyexe.so", false)]
    start("./ruby", "/root/bin")
    show[libruby_path("/native/libruby.so", "./ruby", nil, "/native/librubyexe.so", false)]
  RUBY
end
