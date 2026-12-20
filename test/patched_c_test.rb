# frozen_string_literal: true

require_relative "test_helper"

# The patches that mend a bug of CRuby's that a phone's C library meets
# and a desktop's does not, each shown on this computer: the lines of
# Ruby's own file it changes, compiled into an extension against this
# Ruby with a stand-in for the phone's C library, as Ruby has them and as
# the patch makes them.
class PatchedCTest < Minitest::Test
  include CompiledC

  # In an iOS app getgroups fails, and rb_group_member took its -1 for a
  # count, so File::Stat#readable? raised ArgumentError for a file of
  # another group. With the patch the process is in no other group, and
  # the check goes on to the bits for others.
  def test_rb_group_member_answers_false_where_getgroups_fails
    patched = Patch.load("file-getgroups-failure").apply_to("file.c", GROUP_MEMBER_LINES)

    assert_equal "malloc: possible integer overflow", compile_and_run("member", harness(GROUP_MEMBER_LINES), GROUP_MEMBER_SCRIPT)[0, 33]
    assert_equal "false\n", compile_and_run("member", harness(patched), GROUP_MEMBER_SCRIPT)
  end

  # rb_group_member's lines that count the process's groups.
  GROUP_MEMBER_LINES = "    groups = getgroups(0, NULL);\n    gary = ALLOCV_N(GETGROUPS_T, v, groups);\n"

  # rb_group_member inside an extension of this Ruby's, with +lines+
  # counting the groups, and a getgroups that fails as an iOS app's does.
  private def harness(lines)
    <<~C
      #include <ruby.h>
      #include <errno.h>
      #include <unistd.h>
      #define GETGROUPS_T gid_t
      static int fails(int size, GETGROUPS_T *list) { (void)size; (void)list; errno = EINVAL; return -1; }
      #define getgroups fails
      static int
      member(GETGROUPS_T gid)
      {
          int rv = FALSE;
          int groups;
          VALUE v = 0;
          GETGROUPS_T *gary;
          int anum = -1;

      #{lines.chomp}
          anum = getgroups(groups, gary);
          while (--anum >= 0) if (gary[anum] == gid) rv = TRUE;
          if (v) ALLOCV_END(v);
          return rv;
      }
      static VALUE member_p(VALUE self, VALUE gid) { (void)self; return member((GETGROUPS_T)NUM2INT(gid)) ? Qtrue : Qfalse; }
      void Init_member(void) { rb_define_global_function("group_member?", member_p, 1); }
    C
  end

  GROUP_MEMBER_SCRIPT = <<~RUBY
    require %<extension>s
    begin
      p group_member?(12_345)
    rescue ArgumentError => e
      puts e.message
    end
  RUBY

  # bionic has d_type but no IFTODT, so Ruby's dir.c stats each entry a
  # glob reads. With the patch IFTODT is defined as glibc defines it,
  # and gives each type as readdir names it.
  def test_the_iftodt_the_patch_defines_gives_each_type_as_readdir_names_it
    patched = Patch.load("dir-iftodt").apply_to("dir.c", IFTODT_LINES)

    assert_equal "[1]\n", compile_and_run("iftodt", format(IFTODT_HARNESS, lines: IFTODT_LINES), IFTODT_SCRIPT)
    assert_equal "[0, true, true, true, true]\n", compile_and_run("iftodt", format(IFTODT_HARNESS, lines: patched), IFTODT_SCRIPT)
  end

  # dir.c's choice whether to emulate IFTODT.
  IFTODT_LINES = "#if defined(IFTODT) && defined(DT_UNKNOWN)\n# define EMULATE_IFTODT 0\n#else\n# define EMULATE_IFTODT 1\n#endif\n"

  # The choice in an extension of this Ruby's, on a C library made to
  # lack IFTODT, as bionic does, and to have the entry types that
  # bionic's dirent.h has, which a C library with no d_type, such as
  # Windows', lacks.
  IFTODT_HARNESS = <<~C
    #include <ruby.h>
    #include <dirent.h>
    #include <sys/stat.h>
    #undef IFTODT
    #undef DT_UNKNOWN
    #undef DT_FIFO
    #undef DT_DIR
    #undef DT_REG
    #undef DT_LNK
    #define DT_UNKNOWN 0
    #define DT_FIFO 1
    #define DT_DIR 4
    #define DT_REG 8
    #define DT_LNK 10
    #define TRUTH(test) ((test) ? Qtrue : Qfalse)
    %<lines>s
    static VALUE types(VALUE self) {
        (void)self;
    #if EMULATE_IFTODT
        return rb_ary_new_from_args(1, INT2FIX(EMULATE_IFTODT));
    #else
        return rb_ary_new_from_args(5, INT2FIX(EMULATE_IFTODT), TRUTH(IFTODT(S_IFDIR) == DT_DIR),
            TRUTH(IFTODT(S_IFREG) == DT_REG), TRUTH(IFTODT(S_IFLNK) == DT_LNK), TRUTH(IFTODT(S_IFIFO) == DT_FIFO));
    #endif
    }
    void Init_iftodt(void) { rb_define_global_function("iftodt", types, 0); }
  C

  IFTODT_SCRIPT = "require %<extension>s\np iftodt\n"

  # bionic's fortified umask aborts on a mask with bits beyond 0777,
  # which File.umask(-1) passed. With the patch File.umask passes only
  # the permission bits, as Linux keeps them of any mask.
  def test_file_umask_sets_every_permission_bit_where_umask_refuses_other_bits
    patched = Patch.load("umask-permission-bits").apply_to("file.c", UMASK_LINES)

    assert_match(/\Aumask: called with invalid mask \d+\z/, compile_and_run("umask", format(UMASK_HARNESS, lines: UMASK_LINES), UMASK_SCRIPT))
    assert_equal "777\n", compile_and_run("umask", format(UMASK_HARNESS, lines: patched), UMASK_SCRIPT)
  end

  # rb_file_s_umask's call with an argument.
  UMASK_LINES = "        omask = umask(NUM2MODET(argv[0]));\n"

  # The call in an extension of this Ruby's, with a umask that keeps a
  # mask as Linux does (kernel/sys.c, lines 1906 to 1910 at v6.12) and
  # refuses one as bionic's __umask_chk does (libc/bionic/fortify.cpp,
  # lines 400 to 406 at 731631f), raising where bionic aborts. It is a
  # stand-in, as Windows' umask keeps only the bits for the owner.
  UMASK_HARNESS = <<~C
    #include <ruby.h>
    #include <sys/stat.h>
    static mode_t current;
    static mode_t
    checked(mode_t mode)
    {
        mode_t previous = current;
        if ((mode & 0777) != mode) rb_raise(rb_eRuntimeError, "umask: called with invalid mask %%o", (unsigned int)mode);
        current = mode;
        return previous;
    }
    #undef umask
    #define umask checked
    static VALUE
    set(VALUE self, VALUE mask)
    {
        VALUE argv[1] = {mask};
        mode_t omask;
        (void)self;
    %<lines>s
        (void)omask;
        omask = umask(0);
        return INT2FIX(omask);
    }
    void Init_umask(void) { rb_define_global_function("set_umask", set, 1); }
  C

  UMASK_SCRIPT = <<~RUBY
    require %<extension>s
    begin
      puts set_umask(-1).to_s(8)
    rescue RuntimeError => e
      print e.message
    end
  RUBY

  # In an Android app's process, exit runs the destructors of C++ statics
  # of Android's framework, and libbinder ends a forked child that reaches
  # one holding a binder proxy, as libgraphicsenv's of the GPU service
  # does. So a child that fork's block ended with exit 3 ended there. With
  # the patch the child cleans Ruby up as ruby_stop does, flushes the C
  # library's streams as exit does, and ends with _exit, running none of
  # the process's exit handlers.
  def test_a_forked_child_ends_with_its_status_where_the_process_s_exit_handlers_end_a_child
    patch = Patch.load("process-fork-child-exit")
    patched = patch.added("process.c", containing: "stop_forked_child(int status)") + patch.apply_to("process.c", FORK_LINES)

    assert_equal "at_exit 134\n", compile_and_run("forked", format(FORK_HARNESS, lines: FORK_LINES), FORK_SCRIPT)
    assert_equal "at_exit stdio 3\n", compile_and_run("forked", format(FORK_HARNESS, lines: patched), FORK_SCRIPT)
  end

  # rb_f_fork's child, after the fork.
  FORK_LINES = <<~C
    static VALUE
    forked(VALUE self)
    {
        rb_pid_t pid = NUM2PIDT(rb_funcall(rb_mProcess, rb_intern("_fork"), 0));
        (void)self;
        if (pid == 0) {
            if (rb_block_given_p()) {
                int status;
                rb_protect(rb_yield, Qundef, &status);
                ruby_stop(status);
            }
            return Qnil;
        }
        return PIDT2NUM(pid);
    }
  C

  # The child in an extension of this Ruby's, in a process with an exit
  # handler that ends a forked child, as libbinder ends one with SIGABRT
  # (libs/binder/ProcessState.cpp, verifyNotForked), and with text the C
  # library holds for standard output. In the child, FORKED_FROM holds the
  # parent's process id. Two stand-ins give what Windows' C library
  # differs in: ruby_stop is eval.c's (line 308) with the handler run
  # before exit, since a handler that an extension registers with atexit
  # doesn't end the child there; and _exit ends the process without
  # flushing the C library's streams, as POSIX has it, where Windows'
  # flushes them.
  FORK_HARNESS = <<~C
    #include <ruby.h>
    #include <stdio.h>
    #include <stdlib.h>
    #include <unistd.h>
    #ifdef _WIN32
    # define unflushed_exit(status) TerminateProcess(GetCurrentProcess(), (UINT)(status))
    #else
    # define unflushed_exit(status) _exit(status)
    #endif
    #undef _exit
    #define _exit(status) unflushed_exit(status)
    static pid_t parent;
    static void ends_a_child(void) { if (getpid() != parent) _exit(134); }
    NORETURN(static void ruby_stop_with_handler(int status));
    static void ruby_stop_with_handler(int status) { status = ruby_cleanup(status); ends_a_child(); exit(status); }
    #define ruby_stop ruby_stop_with_handler
    static VALUE buffer(VALUE self, VALUE text) { (void)self; fputs(StringValueCStr(text), stdout); return Qnil; }
    %<lines>s
    void
    Init_forked(void)
    {
        const char *from = getenv("FORKED_FROM");
        parent = from ? (pid_t)atoi(from) : getpid();
        rb_define_global_function("forked", forked, 0);
        rb_define_global_function("buffer", buffer, 1);
    }
  C

  # The script replaces Process._fork, which a computer with no fork, such
  # as Windows, can't run: the parent starts the script again as the child,
  # where Process._fork returns 0.
  FORK_SCRIPT = <<~RUBY
    require %<extension>s
    def Process._fork
      return 0 if ENV.key?("FORKED_FROM")

      Process.spawn({"FORKED_FROM" => Process.pid.to_s}, RbConfig.ruby, $0)
    end
    pid = forked do
      at_exit { $stdout.print "at_exit " }
      buffer "stdio "
      exit 3
    end
    puts Process.wait2(pid).last.exitstatus
  RUBY

  # iOS marks system() unavailable and has no fork, so Ruby's
  # rb_spawn_process, which starts a program with system() where fork
  # doesn't work, must not call it there. Without the patch it calls
  # system() whether or not configure found it, and where configure
  # found it, it still does.
  def test_a_spawn_calls_system_only_where_configure_found_it_and_otherwise_fails_with_eperm
    patched = Patch.load("process-spawn-without-system").apply_to("process.c", SPAWN_LINES)

    assert_equal "[1, 1, false]\n", compile_and_run("spawn", spawn_harness(SPAWN_LINES, found: false), SPAWN_SCRIPT)
    assert_equal "[-1, 0, true]\n", compile_and_run("spawn", spawn_harness(patched, found: false), SPAWN_SCRIPT)
    assert_equal "[1, 1, false]\n", compile_and_run("spawn", spawn_harness(patched, found: true), SPAWN_SCRIPT)
  end

  # The lines of rb_spawn_process that start a program without fork.
  SPAWN_LINES = <<~C
    #if !defined HAVE_WORKING_FORK || USE_SPAWNV
        VALUE prog;
        struct rb_execarg sarg;
    # if !defined HAVE_SPAWNV
        int status;
    # endif
    #endif

    # if defined HAVE_SPAWNV
        if (pid == -1) {
            rb_last_status_set(0x7f << 8, pid);
        }
    # else
        status = system(rb_execarg_commandline(eargp, &prog));
        pid = 1;\t\t\t/* dummy */
        rb_last_status_set((status & 0xff) << 8, pid);
    # endif
  C

  # The lines inside a function that answers the pid, how many times
  # system() was called, and whether errno is EPERM, with a system() that
  # counts its calls, where configure found system() (+found+) or not.
  private def spawn_harness(lines, found:)
    <<~C
      #include <ruby.h>
      #include <errno.h>
      #undef HAVE_WORKING_FORK
      #undef HAVE_SPAWNV
      #undef HAVE_SYSTEM
      #{'#define HAVE_SYSTEM 1' if found}
      #define USE_SPAWNV 0
      #define rb_last_status_set(status, pid) ((void)(status), (void)(pid))
      #define rb_execarg_commandline(eargp, prog) "true"
      struct rb_execarg { int unused; };
      static int calls;
      static int counted_system(const char *command) { (void)command; calls++; return 0; }
      #define system counted_system
      static VALUE
      spawn_it(VALUE self)
      {
          int pid = 0;
          struct rb_execarg *eargp = NULL;
          (void)self; (void)eargp;
      #{lines.chomp}
          return rb_ary_new_from_args(3, INT2FIX(pid), INT2FIX(calls), errno == EPERM ? Qtrue : Qfalse);
      }
      void Init_spawn(void) { rb_define_global_function("spawn_it", spawn_it, 0); }
    C
  end

  SPAWN_SCRIPT = <<~RUBY
    require %<extension>s
    p spawn_it
  RUBY

  # Ruby's rb_dir_getwd_ospath returns the string that dir.c caches, and
  # process.c hides what it saves of the working folder to restore after a
  # spawn, which clears its class. Without fork, a spawn given chdir: hid
  # the cached string, and the next Dir.getwd shared a string with no
  # class, whose first method call ended the process. With the patch the
  # spawn hides a copy.
  def test_a_spawn_with_chdir_saves_a_copy_of_the_working_folder_and_leaves_the_cached_string_its_class
    patched = Patch.load("process-spawn-chdir-saves-copy").apply_to("process.c", CHDIR_LINES)

    assert_equal "[false, \"/\"]\n", compile_and_run("chdir", chdir_harness(CHDIR_LINES), CHDIR_SCRIPT)
    assert_equal "[true, \"/\"]\n", compile_and_run("chdir", chdir_harness(patched), CHDIR_SCRIPT)
  end

  # rb_execarg_run_options' lines that save the working folder.
  CHDIR_LINES = <<~C.gsub(/^/, "    ")
    if (eargp->chdir_given) {
        if (sargp) {
            sargp->chdir_given = 1;
            sargp->chdir_dir = hide_obj(rb_dir_getwd_ospath());
        }
        if (chdir(RSTRING_PTR(eargp->chdir_dir)) == -1) { /* async-signal-safe */
            ERRMSG("chdir");
            return -1;
        }
    }
  C

  # The lines in a function that answers whether the cached string still
  # has its class, and what the saved string holds, with dir.c's
  # rb_dir_getwd_ospath, which returns one cached string every time, and
  # process.c's hide_obj.
  private def chdir_harness(lines)
    <<~C
      #include <ruby.h>
      #define hide_obj rb_obj_hide
      #define ERRMSG(msg) ((void)(msg))
      struct rb_execarg { int chdir_given; VALUE chdir_dir; };
      static VALUE last_cwd;
      static VALUE
      rb_dir_getwd_ospath(void)
      {
          if (!last_cwd) {
              last_cwd = rb_str_freeze(rb_str_new_cstr("/"));
              rb_gc_register_address(&last_cwd);
          }
          return last_cwd;
      }
      static VALUE
      save_cwd(VALUE self)
      {
          struct rb_execarg given = {1, rb_str_new_cstr("/")}, saved = {0, Qnil};
          struct rb_execarg *eargp = &given, *sargp = &saved;
          char errmsg[1];
          (void)self; (void)errmsg;
      #{lines.chomp}
          return rb_ary_new_from_args(2, RBASIC_CLASS(last_cwd) ? Qtrue : Qfalse, rb_str_new(RSTRING_PTR(saved.chdir_dir), RSTRING_LEN(saved.chdir_dir)));
      }
      void Init_chdir(void) { rb_define_global_function("save_cwd", save_cwd, 0); }
    C
  end

  CHDIR_SCRIPT = <<~RUBY
    require %<extension>s
    p save_cwd
  RUBY

  # On Apple systems file.c defines mutable_CFString_new, which every
  # normalized path needs, only where fork works, so a Ruby built without
  # fork, as iOS's is, fails to compile it. The stand-ins for
  # CoreFoundation let a computer of any system compile the lines.
  def test_the_cfstring_helper_is_defined_where_fork_doesnt_work
    patched = Patch.load("file-apple-cfstring-without-fork").apply_to("file.c", CFSTRING_LINES)

    assert_raises(Minitest::Assertion) { compile_and_run("cfstring", cfstring_harness(CFSTRING_LINES), CFSTRING_SCRIPT) }
    assert_equal "true\n", compile_and_run("cfstring", cfstring_harness(patched), CFSTRING_SCRIPT)
    assert_equal "true\n", compile_and_run("cfstring", cfstring_harness(patched, fork: true), CFSTRING_SCRIPT)
  end

  # The lines of file.c that define the helper and the function that
  # prepares a fork, with the helper's body shortened.
  CFSTRING_LINES = <<~C
    # define NORMALIZE_UTF8PATH 1

    # ifdef HAVE_WORKING_FORK
    static CFMutableStringRef
    mutable_CFString_new(CFStringRef *s, const char *ptr, rb_len_t len)
    {
        return (void)ptr, (void)len, *s = NULL;
    }

    #   define mutable_CFString_release(m, s) (CFRelease(m), CFRelease(s))

    static void
    rb_CFString_class_initialize_before_fork(void)
    {
    }
    # endif /* HAVE_WORKING_FORK */
  C

  private def cfstring_harness(lines, fork: false)
    <<~C
      #include <ruby.h>
      #ifndef __APPLE__
      # define __APPLE__ 1
      #endif
      #undef HAVE_WORKING_FORK
      #{'#define HAVE_WORKING_FORK 1' if fork}
      typedef void *CFStringRef;
      typedef void *CFMutableStringRef;
      typedef long rb_len_t;
      #define CFRelease(object) ((void)(object))
      #{lines.chomp}
      static VALUE
      normalize(VALUE self)
      {
          CFStringRef s;
          CFMutableStringRef m = mutable_CFString_new(&s, "/", 1);
          mutable_CFString_release(m, s);
          return Qtrue;
      }
      void Init_cfstring(void) { rb_define_global_function("normalize", normalize, 0); }
    C
  end

  CFSTRING_SCRIPT = <<~RUBY
    require %<extension>s
    p normalize
  RUBY
end
