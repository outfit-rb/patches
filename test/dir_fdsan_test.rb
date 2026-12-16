# frozen_string_literal: true

require_relative "test_helper"

# The patch that has Android's Ruby let two Dirs share a descriptor, shown
# on this computer: the C it adds to Ruby's dir.c, compiled into an
# extension against this Ruby, over a stand-in for bionic's DIR and fdsan.
class DirFdsanTest < Minitest::Test
  include CompiledC

  # Linux lets Dir.for_fd make a second DIR on a Dir's descriptor, and
  # lets each close it, the second with EBADF. bionic ends the process at
  # the first fdopendir, and at a closedir of a descriptor its DIR doesn't
  # own, which the stand-in counts as an error. With the patch neither
  # call errs, the second close gives EBADF in either order, a DIR that
  # owns its descriptor closes as before, and fdsan's errors are back on.
  def test_two_dirs_share_a_descriptor_and_the_second_close_gives_ebadf_in_either_order
    patched = Patch.load("dir-fdsan-shared-descriptor").added("dir.c").sub("# include <dlfcn.h>\n", "")

    assert_equal "errors=3 second=EBADF level=3\nerrors=3 second=EBADF level=3\n", compile_and_run("shared", format(HARNESS, patch: ""), SCRIPT)
    assert_equal "errors=0 second=EBADF level=3\nerrors=0 second=EBADF level=3\n", compile_and_run("shared", format(HARNESS, patch: patched), SCRIPT)
  end

  # Android before API 29 has no fdsan, so dlsym finds none of its calls
  # and the patch leaves Dirs as Ruby has them.
  def test_a_dir_opens_and_closes_where_there_is_no_fdsan
    patched = Patch.load("dir-fdsan-shared-descriptor").added("dir.c").sub("# include <dlfcn.h>\n", "")

    assert_equal "errors=0 second=EBADF level=3\nerrors=0 second=EBADF level=3\n",
                 compile_and_run("shared", format(HARNESS, patch: patched).sub("#define HAS_FDSAN 1", "#define HAS_FDSAN 0"), SCRIPT)
  end

  # The patch's lines, in an extension. The stand-ins keep what bionic
  # keeps (libc/bionic/dirent.cpp and fdsan.cpp at main): a table of
  # each descriptor's owner, which a DIR takes with a compare-and-swap
  # from none at fdopendir and gives up with one at closedir, leaving it
  # as it was when the owner isn't the one expected; and an error when
  # that fails, or when a descriptor is closed that isn't open. The
  # errors are counted, where bionic's level of 3 ends the process, and
  # the patch's lines are kept for Android, as they are on other computers. A
  # DIR, dirfd, fdopendir, closedir, dlsym, and RTLD_DEFAULT are given
  # here as Windows, which has none of them as bionic does, lacks them.
  HARNESS = <<~C
    #include <ruby.h>
    #include <errno.h>
    #include <stdint.h>
    #include <stdlib.h>
    #undef DIR
    #undef dirfd
    #undef fdopendir
    #undef closedir
    #define __ANDROID__ 1
    #define HAS_FDSAN 1
    #define RTLD_DEFAULT 0
    #define dlsym fake_dlsym
    #define TABLE 16
    typedef struct { int fd; } DIR;
    static int open_fds[TABLE], level = 3, errors;
    static uint64_t owners[TABLE];
    static uint64_t fake_create_owner_tag(int type, uint64_t value) { return ((uint64_t)type << 56) | (value & (((uint64_t)1 << 56) - 1)); }
    static uint64_t fake_get_owner_tag(int fd) { return owners[fd]; }
    static int fake_set_error_level(int next) { int previous = level; level = next; return previous; }
    static void fake_error(void) { if (HAS_FDSAN && level) errors++; }
    static void
    fake_exchange_owner_tag(int fd, uint64_t expected, uint64_t next)
    {
        if (owners[fd] == expected) owners[fd] = next;
        else fake_error();
    }
    static void *
    fake_dlsym(void *handle, const char *name)
    {
        (void)handle;
        if (!HAS_FDSAN) return NULL;
        if (!strcmp(name, "android_fdsan_create_owner_tag")) return (void *)fake_create_owner_tag;
        if (!strcmp(name, "android_fdsan_get_owner_tag")) return (void *)fake_get_owner_tag;
        if (!strcmp(name, "android_fdsan_set_error_level")) return (void *)fake_set_error_level;
        if (!strcmp(name, "android_fdsan_exchange_owner_tag")) return (void *)fake_exchange_owner_tag;
        return NULL;
    }
    static int dirfd(DIR *dirp) { return dirp->fd; }
    static DIR *
    fdopendir(int fd)
    {
        DIR *dirp = malloc(sizeof(DIR));
        dirp->fd = fd;
        if (HAS_FDSAN) fake_exchange_owner_tag(fd, 0, fake_create_owner_tag(2, (uintptr_t)dirp));
        return dirp;
    }
    static int
    closedir(DIR *dirp)
    {
        int fd = dirp->fd, closed = open_fds[fd];
        if (HAS_FDSAN) fake_exchange_owner_tag(fd, fake_create_owner_tag(2, (uintptr_t)dirp), 0);
        free(dirp);
        open_fds[fd] = 0;
        if (closed) return 0;
        fake_error();
        errno = EBADF;
        return -1;
    }
    %<patch>s
    static DIR *dirs[TABLE * 2];
    static int taken;
    static VALUE
    open_dir(VALUE self, VALUE fd)
    {
        (void)self;
        open_fds[NUM2INT(fd)] = 1;
        dirs[taken] = fdopendir(NUM2INT(fd));
        return INT2NUM(taken++);
    }
    static VALUE
    share_dir(VALUE self, VALUE dir)
    {
        (void)self;
        dirs[taken] = fdopendir(dirfd(dirs[NUM2INT(dir)]));
        return INT2NUM(taken++);
    }
    static VALUE
    close_dir(VALUE self, VALUE dir)
    {
        (void)self;
        return INT2NUM(closedir(dirs[NUM2INT(dir)]) == 0 ? 0 : errno);
    }
    static VALUE report(VALUE self) { (void)self; return rb_ary_new_from_args(2, INT2NUM(errors), INT2NUM(level)); }
    void
    Init_shared(void)
    {
        rb_define_global_function("open_dir", open_dir, 1);
        rb_define_global_function("share_dir", share_dir, 1);
        rb_define_global_function("close_dir", close_dir, 1);
        rb_define_global_function("report", report, 0);
    }
  C

  # Each order of the two closes: the descriptor's own DIR first, and the
  # one that shares it first. Each prints the errors fdsan found, what the
  # second close gave, and fdsan's level.
  SCRIPT = <<~RUBY
    require %<extension>s
    [[3, :owner_first], [4, :sharer_first]].each do |fd, order|
      before = report.first
      owner = open_dir(fd)
      sharer = share_dir(owner)
      first, second = order == :owner_first ? [owner, sharer] : [sharer, owner]
      close_dir(first)
      gave = close_dir(second) == Errno::EBADF::Errno ? "EBADF" : "none"
      puts "errors=\#{report.first - before} second=\#{gave} level=\#{report.last}"
    end
  RUBY
end
