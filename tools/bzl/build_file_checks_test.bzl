"""Unit tests for build_file_checks.bzl."""

load("@bazel_skylib//lib:partial.bzl", "partial")
load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load(":build_file_checks.bzl", "build_file_violations", "resolved_lint_configs")
load(":rust.bzl", "binary_rustc_flags", "lint_config")

_LINT_CONFIG = str(lint_config())

def _macro_rules(function, name, kind, attributes, helpers = []):
    rules = [
        (helper, {"generator_function": function, "generator_name": name, "kind": "filegroup"})
        for helper in helpers
    ]
    main = {"generator_function": function, "generator_name": name, "kind": kind}
    main.update(attributes)
    rules.append((name, main))
    return rules

def _py_test(name, size = "small", tags = [], source = None):
    return _macro_rules(
        "py_test",
        name,
        "py_venv_exec_test",
        {"size": size, "srcs": (":%s.py" % (source or name),), "tags": tags},
        helpers = [name + ".pytest_paths", "_%s.venv" % name],
    )

def _py_library(name, source):
    return [(name, {"kind": "py_library", "srcs": (":" + source,)})]

def _pyright_test(deps):
    return [
        ("pyright_test_deps", {
            "deps": tuple(deps),
            "generator_function": "pyright_test",
            "generator_name": "pyright_test",
            "kind": "_pyright_deps",
        }),
        ("pyright_test", {
            "generator_function": "pyright_test",
            "generator_name": "pyright_test",
            "kind": "py_venv_exec_test",
            "size": "medium",
        }),
    ]

def _test_targets_must_be_small_impl(ctx):
    env = unittest.begin(ctx)
    rules = (
        _py_test("large_test", size = "large") +
        _py_test("manual_test", size = "medium", tags = ["manual"]) +
        [("missing_test", {"kind": "sh_test", "srcs": (":missing_test.sh",)})] +
        _py_test("small_test") +
        [("clippy_test", {"kind": "rust_clippy_test", "tags": ["clippy"]})]
    )
    asserts.equals(env, [
        'test target "large_test" must set size = "small"',
        'test target "missing_test" must set size = "small"',
    ], build_file_violations("tools", rules))
    return unittest.end(env)

_test_targets_must_be_small_test = unittest.make(_test_targets_must_be_small_impl)

def _python_targets_are_named_after_their_source_impl(ctx):
    env = unittest.begin(ctx)
    rules = (
        _py_library("generated", "generated.py") +
        _py_library("parser", "parser.py") +
        _py_test("parser_tests", source = "parser_test") +
        _py_library("stubs", "stubs.pyi") +
        _py_library("tools", "__init__.py")
    )
    asserts.equals(env, [
        'py_test "parser_tests" must be named "parser_test"',
    ], build_file_violations("tools", rules))
    return unittest.end(env)

_python_targets_are_named_after_their_source_test = unittest.make(
    _python_targets_are_named_after_their_source_impl,
)

def _package_init_target_is_named_after_its_directory_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(env, [
        'py_library "schema_package" must be named "schema"',
    ], build_file_violations("schema", _py_library("schema_package", "__init__.py")))
    return unittest.end(env)

_package_init_target_is_named_after_its_directory_test = unittest.make(
    _package_init_target_is_named_after_its_directory_impl,
)

def _package_init_target_is_named_init_py_when_directory_name_is_taken_impl(ctx):
    env = unittest.begin(ctx)
    directory_target = [("core", {"embed": (":boolean_go_proto",), "kind": "go_library"})]
    asserts.equals(env, [], build_file_violations("core", directory_target + _py_library("init_py", "__init__.py")))
    asserts.equals(env, [
        'py_library "core_py" must be named "init_py"',
    ], build_file_violations("core", directory_target + _py_library("core_py", "__init__.py")))
    return unittest.end(env)

_package_init_target_is_named_init_py_when_directory_name_is_taken_test = unittest.make(
    _package_init_target_is_named_init_py_when_directory_name_is_taken_impl,
)

def _proto_targets_are_named_after_their_source_impl(ctx):
    env = unittest.begin(ctx)
    rules = [
        ("integers", {"kind": "proto_library", "srcs": (":integers.proto",)}),
        ("integers_py", {"deps": (":integers",), "kind": "py_proto_library"}),
        ("strings_proto", {"kind": "proto_library", "srcs": (":strings.proto",)}),
        ("strings_proto_py", {"deps": (":strings_proto",), "kind": "py_proto_library"}),
    ]
    asserts.equals(env, [
        'proto_library "integers" must be named "integers_proto"',
    ], build_file_violations("schemas", rules))
    return unittest.end(env)

_proto_targets_are_named_after_their_source_test = unittest.make(
    _proto_targets_are_named_after_their_source_impl,
)

def _go_targets_are_named_after_their_directory_impl(ctx):
    env = unittest.begin(ctx)
    rules = (
        _macro_rules("go_binary_macro", "buf", "go_binary", {"embed": (":main",)}) +
        [
            ("main", {"kind": "go_library", "srcs": (":main.go",)}),
            ("main_test", {"kind": "go_test", "size": "small", "srcs": (":main_test.go",)}),
        ]
    )
    asserts.equals(env, [
        'go_library "main" must be named "buf_lib"',
        'go_test "main_test" must be named "buf_test"',
    ], build_file_violations("buf", rules))
    return unittest.end(env)

_go_targets_are_named_after_their_directory_test = unittest.make(
    _go_targets_are_named_after_their_directory_impl,
)

def _targets_must_be_in_alphabetical_order_impl(ctx):
    env = unittest.begin(ctx)
    rules = (
        _py_library("parser", "parser.py") +
        _py_library("ast", "ast.py") +
        _py_test("parser_test")
    )
    asserts.equals(env, [
        '"ast" must come before "parser"',
    ], build_file_violations("tools", rules))
    return unittest.end(env)

_targets_must_be_in_alphabetical_order_test = unittest.make(
    _targets_must_be_in_alphabetical_order_impl,
)

def _order_ignores_meta_targets_impl(ctx):
    env = unittest.begin(ctx)
    rules = (
        [("node_modules", {"generator_function": "npm_link_all_packages", "kind": "filegroup"})] +
        _py_library("ast", "ast.py") +
        _py_library("parser", "parser.py") +
        _pyright_test([":ast", "//tools:parser"])
    )
    asserts.equals(env, [], build_file_violations("tools", rules))
    return unittest.end(env)

_order_ignores_meta_targets_test = unittest.make(_order_ignores_meta_targets_impl)

def _language_proto_targets_follow_their_proto_library_impl(ctx):
    env = unittest.begin(ctx)
    rules = [
        ("boolean_proto", {"kind": "proto_library", "srcs": (":boolean.proto",)}),
        ("boolean_go_proto", {"kind": "go_proto_library", "proto": ":boolean_proto"}),
        ("integers_proto", {"kind": "proto_library", "srcs": (":integers.proto",)}),
        ("integers_proto_py", {"deps": (":integers_proto",), "kind": "py_proto_library"}),
        ("integers_value_proto", {"kind": "proto_library", "srcs": (":integers_value.proto",)}),
    ]
    asserts.equals(env, [], build_file_violations("schemas", rules))
    return unittest.end(env)

_language_proto_targets_follow_their_proto_library_test = unittest.make(
    _language_proto_targets_follow_their_proto_library_impl,
)

def _python_targets_must_be_in_pyright_test_impl(ctx):
    env = unittest.begin(ctx)
    rules = (
        _py_library("ast", "ast.py") +
        _py_library("parser", "parser.py") +
        _pyright_test([":ast"])
    )
    asserts.equals(env, [
        'Python target "parser" must be in the deps of pyright_test "pyright_test"',
    ], build_file_violations("tools", rules))
    return unittest.end(env)

_python_targets_must_be_in_pyright_test_test = unittest.make(
    _python_targets_must_be_in_pyright_test_impl,
)

def _package_without_pyright_test_is_not_checked_for_coverage_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(env, [], build_file_violations("child", _py_library("child", "__init__.py")))
    return unittest.end(env)

_package_without_pyright_test_is_not_checked_for_coverage_test = unittest.make(
    _package_without_pyright_test_is_not_checked_for_coverage_impl,
)

def _codegen_testdata(name):
    return [(name, {"kind": "filegroup"})]

def _codegen_testdata_requires_pyright_test_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(env, [
        "codegen testdata packages must declare a pyright_test for their generated Python",
    ], build_file_violations("move_particle", _codegen_testdata("codegen_testdata")))
    asserts.equals(env, [
        "codegen testdata packages must declare a pyright_test for their generated Python",
    ], build_file_violations("generator", _codegen_testdata("tracing_testdata")))
    asserts.equals(env, [], build_file_violations(
        "move_particle",
        _codegen_testdata("codegen_testdata") + _pyright_test([]),
    ))
    return unittest.end(env)

_codegen_testdata_requires_pyright_test_test = unittest.make(
    _codegen_testdata_requires_pyright_test_impl,
)

def _clippy_tests_must_have_the_clippy_tag_impl(ctx):
    env = unittest.begin(ctx)
    rules = [
        ("clippy_test", {"kind": "rust_clippy_test", "tags": ["clippy"]}),
        ("untagged_clippy_test", {"kind": "rust_clippy_test", "tags": []}),
    ]
    asserts.equals(env, [
        'rust_clippy_test "untagged_clippy_test" must have the "clippy" tag',
    ], build_file_violations("parsing", rules))
    return unittest.end(env)

_clippy_tests_must_have_the_clippy_tag_test = unittest.make(
    _clippy_tests_must_have_the_clippy_tag_impl,
)

def _rust_targets_must_be_in_clippy_test_impl(ctx):
    env = unittest.begin(ctx)
    rules = [
        ("descriptor_proto", {"kind": "rust_prost_library"}),
        ("parser_extension_shared", {
            "generator_function": "pyo3_extension",
            "generator_name": "parser_extension",
            "kind": "rust_cdylib_library",
            "lint_config": _LINT_CONFIG,
        }),
        ("parser_extension", {
            "generator_function": "pyo3_extension",
            "generator_name": "parser_extension",
            "kind": "py_pyo3_library",
        }),
        ("scanner", {"kind": "rust_library", "lint_config": _LINT_CONFIG}),
        ("scanner_test", {"kind": "rust_test", "lint_config": _LINT_CONFIG, "size": "small"}),
        ("terminals", {"kind": "rust_library", "lint_config": _LINT_CONFIG}),
        ("clippy_test", {
            "kind": "rust_clippy_test",
            "tags": ["clippy"],
            "targets": ["//define/compiler/parsing:scanner", "//define/compiler/parsing:scanner_test"],
        }),
    ]
    asserts.equals(env, [
        'Rust target "parser_extension_shared" must be in the targets of a rust_clippy_test',
        'Rust target "terminals" must be in the targets of a rust_clippy_test',
    ], build_file_violations("parsing", rules))
    return unittest.end(env)

_rust_targets_must_be_in_clippy_test_test = unittest.make(
    _rust_targets_must_be_in_clippy_test_impl,
)

def _rust_targets_must_use_the_lint_config_impl(ctx):
    env = unittest.begin(ctx)
    rules = [
        ("descriptor_proto", {"kind": "rust_prost_library"}),
        ("generator", {
            "kind": "rust_binary",
            "lint_config": "@crates//:other_lints",
            "rustc_flags": tuple(binary_rustc_flags()),
        }),
        ("scanner", {"kind": "rust_library", "lint_config": _LINT_CONFIG}),
        ("scanner_test", {"kind": "rust_test", "size": "small"}),
        ("clippy_test", {
            "kind": "rust_clippy_test",
            "tags": ["clippy"],
            "targets": [
                "//define/compiler/parsing:generator",
                "//define/compiler/parsing:scanner",
                "//define/compiler/parsing:scanner_test",
            ],
        }),
    ]
    asserts.equals(env, [
        'Rust target "generator" must set lint_config = lint_config() from //tools/bzl:rust.bzl',
        'Rust target "scanner_test" must set lint_config = lint_config() from //tools/bzl:rust.bzl',
    ], build_file_violations("parsing", rules))
    return unittest.end(env)

_rust_targets_must_use_the_lint_config_test = unittest.make(
    _rust_targets_must_use_the_lint_config_impl,
)

def _in_parsing(label):
    if label.startswith(":"):
        return Label("//define/compiler/parsing" + label)
    return Label(label)

def _lint_config_in_another_package_is_refused_impl(ctx):
    env = unittest.begin(ctx)
    rules = [
        ("scanner", {"kind": "rust_library", "lint_config": ":rust_lint_config"}),
        ("scanner_test", {"kind": "rust_test", "lint_config": _LINT_CONFIG, "size": "small"}),
        ("clippy_test", {
            "kind": "rust_clippy_test",
            "tags": ["clippy"],
            "targets": [
                "//define/compiler/parsing:scanner",
                "//define/compiler/parsing:scanner_test",
            ],
        }),
    ]
    asserts.equals(env, [
        'Rust target "scanner" must set lint_config = lint_config() from //tools/bzl:rust.bzl',
    ], build_file_violations("parsing", resolved_lint_configs(rules, _in_parsing)))
    return unittest.end(env)

_lint_config_in_another_package_is_refused_test = unittest.make(
    _lint_config_in_another_package_is_refused_impl,
)

def _rust_binaries_must_use_the_binary_rustc_flags_impl(ctx):
    env = unittest.begin(ctx)
    rules = [
        ("formatter", {"kind": "rust_binary", "lint_config": _LINT_CONFIG}),
        ("generator", {
            "kind": "rust_binary",
            "lint_config": _LINT_CONFIG,
            "rustc_flags": ("-Ccodegen-units=1",),
        }),
        ("scanner", {
            "kind": "rust_binary",
            "lint_config": _LINT_CONFIG,
            "rustc_flags": tuple(binary_rustc_flags()),
        }),
        ("scanner_test", {"kind": "rust_test", "lint_config": _LINT_CONFIG, "size": "small"}),
        ("clippy_test", {
            "kind": "rust_clippy_test",
            "tags": ["clippy"],
            "targets": [
                "//define/compiler/parsing:formatter",
                "//define/compiler/parsing:generator",
                "//define/compiler/parsing:scanner",
                "//define/compiler/parsing:scanner_test",
            ],
        }),
    ]
    asserts.equals(env, [
        'Rust binary "formatter" must set rustc_flags = binary_rustc_flags() from //tools/bzl:rust.bzl',
        'Rust binary "generator" must set rustc_flags = binary_rustc_flags() from //tools/bzl:rust.bzl',
    ], build_file_violations("parsing", rules))
    return unittest.end(env)

_rust_binaries_must_use_the_binary_rustc_flags_test = unittest.make(
    _rust_binaries_must_use_the_binary_rustc_flags_impl,
)

def _genrules_are_refused_impl(ctx):
    env = unittest.begin(ctx)
    rules = [
        ("greeting_test_0__deps", {
            "generator_function": "build_test",
            "generator_name": "greeting_test",
            "kind": "genrule",
        }),
        ("greeting_test", {
            "generator_function": "build_test",
            "generator_name": "greeting_test",
            "kind": "_empty_test",
            "size": "small",
        }),
        ("plain", {"kind": "genrule"}),
    ]
    asserts.equals(env, [
        'genrule "plain" must be run_generator from //tools/bzl:run_generator.bzl',
    ], build_file_violations("tools", rules))
    return unittest.end(env)

_genrules_are_refused_test = unittest.make(_genrules_are_refused_impl)

def build_file_checks_test_suite(name):
    """Creates the unit tests for build_file_checks.bzl.

    Args:
        name: Name of the test suite.
    """
    unittest.suite(
        name,
        *[
            # --config=windows_vm skips this tag; see .bazelrc.
            partial.make(test, size = "small", tags = ["skylib_unittest"])
            for test in [
                _test_targets_must_be_small_test,
                _python_targets_are_named_after_their_source_test,
                _package_init_target_is_named_after_its_directory_test,
                _package_init_target_is_named_init_py_when_directory_name_is_taken_test,
                _proto_targets_are_named_after_their_source_test,
                _go_targets_are_named_after_their_directory_test,
                _targets_must_be_in_alphabetical_order_test,
                _order_ignores_meta_targets_test,
                _language_proto_targets_follow_their_proto_library_test,
                _python_targets_must_be_in_pyright_test_test,
                _package_without_pyright_test_is_not_checked_for_coverage_test,
                _codegen_testdata_requires_pyright_test_test,
                _clippy_tests_must_have_the_clippy_tag_test,
                _rust_targets_must_be_in_clippy_test_test,
                _rust_targets_must_use_the_lint_config_test,
                _lint_config_in_another_package_is_refused_test,
                _rust_binaries_must_use_the_binary_rustc_flags_test,
                _genrules_are_refused_test,
            ]
        ],
    )
