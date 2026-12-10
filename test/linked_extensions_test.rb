# frozen_string_literal: true

require_relative "test_helper"

# The C that load-linked-extensions.patch adds to load.c, compiled into
# an extension of the Ruby running the tests, with stand-ins for load.c's
# own functions.
class LinkedExtensionsTest < Minitest::Test
  include CompiledC

  def setup
    skip "the phones' rubies are built on macOS and Linux" if Gem.win_platform?
    @added = Patch.load("load-linked-extensions").added("load.c")
  end

  # The gate finds a gem's linked extension only while a folder named for
  # the gem is on $LOAD_PATH, and every other linked extension always.
  def test_the_gate_finds_a_gems_extension_while_a_folder_named_for_the_gem_is_on_the_load_path
    gate = c_between("/* Each bundled gem's extension", "/* The features a linked extension")
    table = gate.sub("    {NULL, NULL},\n", "    {\"gate.so\", \"gate-1.0.0\"},\n    {NULL, NULL},\n")

    assert_equal "[false, true, false, true]\n", compile_and_run("gate", GATE_HARNESS.sub("GATE\n", table), GATE_SCRIPT)
  end

  # The features a require of an extension's file by its path or by
  # DLEXT (here ".bundle", as on iOS) turns into, where it finds no file:
  # each made relative to the folders on $LOAD_PATH that hold it, with
  # ".so"; none for a Ruby file, another extension, or a relative name
  # Ruby's own lookup has tried.
  def test_a_path_or_dlext_names_the_features_a_linked_extension_is_registered_as
    features = c_between("/* The features a linked extension", nil)
    both = ["adder/adder.so", "lib/adder/adder.so"]
    expected = [both, both, both, ["syslog_ext.so"], ["adder/adder.so"], [], [], [], [], []]

    assert_equal "#{expected.inspect}\n", compile_and_run("linked", LINKED_HARNESS.sub("LINKED\n", features), LINKED_SCRIPT)
  end

  # The added C from the line that begins with +from+ up to the one that
  # begins with +to+, or to the end of the first function after it.
  private def c_between(from, to)
    start = @added.index(from) or flunk "load.c's patch adds no #{from}"
    stop = to ? @added.index(to, start) : @added.index("\n}\n", start) + 3
    @added[start...stop]
  end

  # The gate inside an extension of this Ruby's, which load.c's own
  # get_expanded_load_path stands in for.
  GATE_HARNESS = <<~C
    #include <ruby.h>
    #include <string.h>
    typedef void rb_box_t;
    static VALUE get_expanded_load_path(rb_box_t *box) { (void)box; return rb_gv_get("$LOAD_PATH"); }
    GATE
    static VALUE reachable(VALUE self, VALUE feature) {
        (void)self;
        return linked_gem_extension_reachable_p(NULL, StringValueCStr(feature)) ? Qtrue : Qfalse;
    }
    void Init_gate(void) { rb_define_global_function("gate_reachable?", reachable, 1); }
  C

  # What the gate answers for a gem's extension and etc's, before the
  # gem's folders are on $LOAD_PATH, beside a folder whose name only
  # starts with the gem's, and with the gem's extension folder.
  GATE_SCRIPT = <<~RUBY
    require %<extension>s
    before = [gate_reachable?("gate.so"), gate_reachable?("etc.so")]
    $LOAD_PATH << "/gems/extensions/arm64-darwin/4.1.0-static/gate-1.0.00" << "/gems/gate-1.0.0/lib"
    between = gate_reachable?("gate.so")
    $LOAD_PATH << "/gems/extensions/arm64-darwin/4.1.0-static/gate-1.0.0"
    p [*before, between, gate_reachable?("gate.so")]
  RUBY

  # linked_extension_features inside an extension of this Ruby's, with
  # iOS's DLEXT and stand-ins for load.c's own functions.
  LINKED_HARNESS = <<~C
    #include <ruby.h>
    #include <string.h>
    #undef DLEXT
    #define DLEXT ".bundle"
    typedef void rb_box_t;
    void *memrchr(const void *, int, size_t);
    static VALUE get_expanded_load_path(rb_box_t *box) { (void)box; return rb_gv_get("$LOAD_PATH"); }
    LINKED
    static VALUE features(VALUE self, VALUE name) { (void)self; return linked_extension_features(NULL, name); }
    void Init_linked(void) { rb_define_global_function("linked_features", features, 1); }
  C

  # The names: a path with ".bundle", one with ".so", one in two folders
  # of $LOAD_PATH, one with no extension, and a relative ".bundle"; then
  # a relative ".so" and a relative name with none, which Ruby's own
  # lookup tried, a Ruby file, another extension, and a path under no
  # folder of $LOAD_PATH.
  LINKED_SCRIPT = <<~RUBY
    require %<extension>s
    $LOAD_PATH.unshift("/gems/adder-1.0.0/lib", "/gems/adder-1.0.0", "/ext/syslog-0.3.0")
    names = %%w[/gems/adder-1.0.0/lib/adder/adder.bundle /gems/adder-1.0.0/lib/adder/adder.so /gems/adder-1.0.0/lib/adder/adder
      /ext/syslog-0.3.0/syslog_ext adder/adder.bundle adder/adder.so adder/adder /gems/adder-1.0.0/lib/adder.rb
      /gems/adder-1.0.0/lib/adder.dylib /elsewhere/adder.bundle]
    p names.map { |name| linked_features(name) }
  RUBY
end
