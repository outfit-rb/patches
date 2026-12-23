# frozen_string_literal: true

require_relative "test_helper"

# The patch that builds YJIT into a MinGW Ruby, shown on this computer:
# the lines of Ruby's configure that it changes, run by sh for each
# target, and those of its makefiles, read by make.
class ConfigureWindowsYjitTest < Minitest::Test
  PATCH = "configure-windows-yjit"

  # What configure adds to LIBS for each target's Rust.
  LIBRARIES = {
    "mingw32" => "-lm -lntdll -luserenv -ldbghelp -lsynchronization",
    "linux-gnu" => "-lm",
    "openbsd7" => "-lm",
  }.freeze

  def test_configure_takes_enable_yjit_for_a_mingw_target
    patched = Patch.load(PATCH).apply_to("configure", REFUSAL)

    assert_equal "refused", sh("#{REFUSES}#{REFUSAL}echo taken", "mingw32")
    assert_equal "taken", sh("#{REFUSES}#{patched}echo taken", "mingw32")
  end

  def test_configure_links_the_windows_libraries_rust_needs_for_mingw_targets_alone
    patched = Patch.load(PATCH).apply_to("configure", LIBS)

    assert_equal(LIBRARIES, LIBRARIES.to_h { |target, _| [target, sh("LIBS=-lm\n#{patched}echo \"$LIBS\"", target)] })
  end

  def test_make_links_rust_s_archive_after_every_object_of_ruby_s
    patched = Patch.load(PATCH).apply_to("common.mk", OBJECTS)

    assert_equal "jit.o libyjit.o cont.o lgamma_r.o", make("#{OBJECTS}#{PRINTED}")
    assert_equal "jit.o cont.o lgamma_r.o libyjit.o", make("#{patched}#{PRINTED}")
  end

  def test_make_gives_the_linker_rust_s_archive_as_it_is_for_mingw_targets_alone
    patched = Patch.load(PATCH).apply_to("defs/jit.mk", LINK)

    assert_equal "cp libyjit.a libyjit.o", make(patched, "target_os=mingw32")
    assert_equal "ld -r -o libyjit.o --whole-archive libyjit.a", make(patched, "target_os=linux-gnu")
  end

  # as_fn_error, as these lines of configure call it.
  REFUSES = "as_fn_error() { echo refused; exit 0; }\n"

  # configure's lines that refuse YJIT for a MinGW target.
  REFUSAL = <<~'SH'
    case yes in #(
      yes|dev|stats|dev_nodebug) :

        case "$target_os" in #(
      mingw*) :

            as_fn_error $? "YJIT is not supported on mingw. Use win32\configure.bat --enable-yjit on mswin instead" "$LINENO" 5
         ;; #(
      *) :
         ;;
    esac
        if test x"$RUSTC" = "xno"
    then :
      echo no rustc
    fi
     ;; #(
      *) :
         ;;
    esac
  SH

  # configure's lines that add what a target's Rust needs.
  LIBS = <<~'SH'
        case "$target_os" in #(
      openbsd*) :

            # Link libc++abi (which requires libpthread) for _Unwind_* functions needed by rust stdlib
            LDFLAGS="$LDFLAGS -lpthread -lc++abi"
         ;; #(
      *) :
         ;;
    esac
  SH

  # common.mk's last objects, in the order make links them, and what the
  # tests give each.
  OBJECTS = <<~MAKE
    JIT_OBJ = jit.o
    RUST_LIBOBJ = libyjit.o
    COROUTINE_OBJ = cont.o
    MISSING = lgamma_r.o
    COMMONOBJS = \\
    \t\t$(JIT_OBJ) \\
    \t\t$(RUST_LIBOBJ) \\
    \t\t$(COROUTINE_OBJ) \\
    \t\t$(DTRACE_OBJ) \\
    \t\t$(BUILTIN_ENCOBJS) \\
    \t\t$(BUILTIN_TRANSOBJS) \\
    \t\t$(MISSING)

  MAKE

  PRINTED = "all:\n\t@echo $(COMMONOBJS)\n"

  # defs/jit.mk's rule that makes an object of Rust's archive.
  LINK = <<~MAKE
    CP = echo cp
    LD = echo ld
    Q = @
    RUST_LIB = libyjit.a
    libyjit.o:
    ifneq ($(findstring darwin,$(target_os)),)
    \t$(Q) $(CC) -nodefaultlibs -r -o $@ -exported_symbols_list $(RUST_LIB_SYMBOLS) $(RUST_LIB)
    else
    \t$(Q) $(LD) -r -o $@ --whole-archive $(RUST_LIB)
    endif
  MAKE

  # What +lines+, run by sh for the target system +os+, print.
  private def sh(lines, os)
    run_in_folder("sh", "-e", "-c", "target_os=$1\n#{lines}", "sh", os)
  end

  # What make prints as it makes the first target of +makefile+, given
  # +variables+.
  private def make(makefile, *variables)
    run_in_folder("make", "-f", "makefile", *variables, "makefile" => makefile)
  end

  private def run_in_folder(*command, **files)
    Dir.mktmpdir do |dir|
      files.each { |name, text| File.binwrite(File.join(dir, name), text) }
      out, status = Open3.capture2e(*command, chdir: dir)
      assert status.success?, "#{command.first} failed:\n#{out}"
      return out.strip
    end
  end
end
