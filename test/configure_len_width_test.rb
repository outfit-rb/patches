# frozen_string_literal: true

require_relative "test_helper"

# The patch that makes lengths 64 bits in a 64-bit MinGW Ruby, shown on
# this computer: the lines of Ruby's configure that it changes, run by sh
# for each target, with the confdefs.h they leave, which configure copies
# into config.h.
class ConfigureLenWidthTest < Minitest::Test
  WIDTH = "#define SIZEOF_RB_LEN_T 8\n"

  # configure names an x86_64 MinGW target's processor x64. Only a target
  # whose pointers are 64 bits takes the width, since value.h refuses an
  # rb_len_t wider than VALUE.
  TARGETS = {
    %w[x64 mingw32] => WIDTH,
    %w[aarch64 mingw32] => WIDTH,
    %w[i686 mingw32] => "",
    %w[x86_64 linux-gnu] => "",
    %w[aarch64 linux-android] => "",
  }.freeze

  def test_configure_makes_lengths_64_bits_for_64_bit_mingw_targets_alone
    patched = Patch.load("configure-windows-len-64-bits").apply_to("configure", LINES)

    assert_equal [""], TARGETS.keys.map { |target| confdefs(LINES, *target) }.uniq
    assert_equal(TARGETS, TARGETS.to_h { |target, _| [target, confdefs(patched, *target)] })
  end

  # configure's lines that set a MinGW target's last preprocessor flag.
  LINES = <<~'SH'
    case "$target_os" in #(
      mingw*) :

      # RUBY_APPEND_OPTION(CPPFLAGS)
    	case " ${CPPFLAGS-} " in #(
      *" -D__MINGW_USE_VC2005_COMPAT "*) :
         ;; #(
      '  ') :
         CPPFLAGS="-D__MINGW_USE_VC2005_COMPAT" ;; #(
      *) :
         CPPFLAGS="$CPPFLAGS -D__MINGW_USE_VC2005_COMPAT" ;;
    esac
     ;; #(
      *) :
         ;;
    esac
  SH

  # What +lines+ leave in confdefs.h for the target +cpu+-+os+.
  private def confdefs(lines, cpu, os)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "confdefs.h")
      File.write(path, "")
      out, status = Open3.capture2e("sh", "-e", "-c", "target_cpu=$1 target_os=$2\n#{lines}", "sh", cpu, os, chdir: dir)
      assert status.success?, "configure's lines failed for #{cpu}-#{os}:\n#{out}"
      File.read(path)
    end
  end
end
