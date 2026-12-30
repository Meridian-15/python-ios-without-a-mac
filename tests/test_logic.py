import unittest

from pythonios.logic import format_counter, runtime_summary


class LogicTests(unittest.TestCase):
    def test_runtime_summary_formats_all_parts(self):
        self.assertEqual(
            runtime_summary((3, 13, 17), "iOS", "arm64"),
            "Python 3.13.17 / iOS / arm64",
        )

    def test_runtime_summary_handles_empty_optional_fields(self):
        self.assertEqual(
            runtime_summary((3, 13, 0), "", ""),
            "Python 3.13.0",
        )

    def test_format_counter_states(self):
        self.assertEqual(format_counter(0), "Ready on iPhone simulator (0 taps)")
        self.assertEqual(format_counter(1), "Button pressed 1 tap")
        self.assertEqual(format_counter(4), "Button pressed 4 taps")


if __name__ == "__main__":
    unittest.main()
