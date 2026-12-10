# frozen_string_literal: true

require_relative "test_helper"

# The patches that mend a bug of CRuby's that a phone's C library meets
# and a desktop's does not, each shown on this computer: the lines of
# Ruby's own file it changes, compiled into an extension against this
# Ruby with a stand-in for the phone's C library, as Ruby has them and as
# the patch makes them.
class PatchedCTest < Minitest::Test
  include CompiledC

  def setup
    skip "the phones' rubies are built on macOS and Linux" if Gem.win_platform?
  end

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
  # lack IFTODT, as bionic does.
  IFTODT_HARNESS = <<~C
    #include <ruby.h>
    #include <dirent.h>
    #include <sys/stat.h>
    #undef IFTODT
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

  # The call in an extension of this Ruby's, with a umask that refuses
  # a mask as bionic's __umask_chk does (libc/bionic/fortify.cpp, lines
  # 400 to 406 at 731631f), raising where bionic aborts.
  UMASK_HARNESS = <<~C
    #include <ruby.h>
    #include <sys/stat.h>
    static mode_t
    checked(mode_t mode)
    {
        if ((mode & 0777) != mode) rb_raise(rb_eRuntimeError, "umask: called with invalid mask %%o", (unsigned int)mode);
        return umask(mode);
    }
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
end
