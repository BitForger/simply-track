import unittest

from comments import find_comments, lowered, problems, remove_comments


def texts(source, suffix=".swift"):
    return [comment["text"] for comment in find_comments(source, suffix)]


def cleaned(source, suffix=".swift"):
    return remove_comments(source, find_comments(source, suffix))


class FindingComments(unittest.TestCase):
    def test_swift_comment_kinds(self):
        self.assertEqual(texts("// a\n\n/// b\nlet c = 1 // d\n/* e /* f */ g */\n"), ["// a", "/// b", "// d", "/* e /* f */ g */"])

    def test_neighbouring_lines_are_one_comment(self):
        self.assertEqual(texts("/// a\n/// b\nlet c = 1\n"), ["/// a\n/// b"])

    def test_swift_strings_are_not_comments(self):
        for literal in ['"https://a.b"', '#"a "// b" c"#', '"""\n// a\n/* b\n"""', '"\\"// a"', '#/https://a/#']:
            self.assertEqual(texts(f"let a = {literal}\n"), [], literal)

    def test_comment_after_a_string_with_interpolation(self):
        self.assertEqual(texts('let a = "\\(b("// c", (1)))//" // d\n'), ["// d"])

    def test_shell(self):
        source = "#!/bin/sh\n# a\necho \"# b\" '# c' $# ${d#e} \\# f # g\n"
        self.assertEqual(texts(source, ".sh"), ["# a", "# g"])

    def test_python(self):
        self.assertEqual(texts("#!/usr/bin/python3\na = '# b'  # c\n", ".py"), ["# c"])

    def test_yaml(self):
        self.assertEqual(texts("a: don't # b\nc: '# d'\ne: f#g\n", ".yml"), ["# b"])


class RemovingComments(unittest.TestCase):
    def test_file_header(self):
        self.assertEqual(cleaned("//\n//  A.swift\n//\n\nimport Foundation\n"), "import Foundation\n")

    def test_mark_leaves_one_blank_line(self):
        self.assertEqual(cleaned("let a = 1\n\n// MARK: - B\n\nlet b = 2\n"), "let a = 1\n\nlet b = 2\n")

    def test_blocks_keep_no_blank_edges(self):
        self.assertEqual(cleaned("enum A {\n    // b\n\n    case c\n\n    // d\n}\n"), "enum A {\n    case c\n}\n")

    def test_trailing_comment(self):
        self.assertEqual(cleaned("let a = 1 // b\nlet c = 2\n"), "let a = 1\nlet c = 2\n")

    def test_inline_comment(self):
        self.assertEqual(cleaned("f(/* a */ b)\n"), "f( b)\n")


class Ratchet(unittest.TestCase):
    def setUp(self):
        self.found = {"a.swift": find_comments("// b\nlet c = 1\n// d\nlet e = 2\n", ".swift")}

    def test_count_in_the_baseline_passes(self):
        self.assertEqual(problems(self.found, {"a.swift": 2}), [])

    def test_more_comments_fail(self):
        self.assertEqual(len(problems(self.found, {})), 2)
        self.assertEqual(len(problems(self.found, {"a.swift": 1})), 3)

    def test_fewer_comments_must_lower_the_baseline(self):
        self.assertEqual(len(problems(self.found, {"a.swift": 3})), 1)
        self.assertEqual(len(problems({}, {"gone.swift": 1})), 1)

    def test_a_comment_that_grows_fails(self):
        grown = {"a.swift": find_comments("// b\n// more\nlet c = 1\n", ".swift")}
        self.assertEqual(len(problems(grown, {"a.swift": 1})), 2)
        self.assertEqual(problems(grown, {"a.swift": 2}), [])

    def test_lowering_never_raises(self):
        self.assertEqual(lowered(self.found, {"a.swift": 5, "gone.swift": 1}), {"a.swift": 2})
        self.assertEqual(lowered(self.found, {"a.swift": 1}), {"a.swift": 1})
        self.assertEqual(lowered(self.found, {}), {})


if __name__ == "__main__":
    unittest.main()
