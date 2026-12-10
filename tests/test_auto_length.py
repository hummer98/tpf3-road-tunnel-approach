"""Tests for tools/auto_length.py: python3 -m unittest discover -s tests

The Auto length table (content/road_tunnel_ramp/auto_length.lua) is made
from the measured rows by the tool; these tests hold the shipped file to
the tool's output and the extrapolation to its documented rule.
"""
import io
import os
import shutil
import sys
import tempfile
import unittest
from contextlib import redirect_stdout

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import auto_length  # noqa: E402


def quiet(fn, *args):
    with redirect_stdout(io.StringIO()):
        return fn(*args)


class UpToDateTest(unittest.TestCase):
    def test_the_shipped_table_is_the_tools_output(self):
        self.assertEqual(quiet(auto_length.main, ["--check"]), 0)

    def test_check_fails_on_a_stale_file_and_a_write_fixes_it(self):
        with tempfile.TemporaryDirectory() as tmp:
            os.makedirs(os.path.join(tmp, "tools", "data"))
            shutil.copy(os.path.join(ROOT, auto_length.DATA), os.path.join(tmp, auto_length.DATA))
            # missing
            self.assertEqual(quiet(auto_length.main, ["--check", "--root", tmp]), 1)
            os.makedirs(os.path.join(tmp, "content", "road_tunnel_ramp"))
            self.assertEqual(quiet(auto_length.main, ["--root", tmp]), 0)
            self.assertEqual(quiet(auto_length.main, ["--check", "--root", tmp]), 0)
            # edited by hand
            path = os.path.join(tmp, auto_length.OUT)
            with open(path, "a", encoding="utf-8") as f:
                f.write("-- edited\n")
            self.assertEqual(quiet(auto_length.main, ["--check", "--root", tmp]), 1)


class TableTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rows = auto_length.read_rows(ROOT)
        cls.table, cls.extra = auto_length.build(cls.rows)

    def measured(self, s, c, d):
        return self.rows[(s, c, d)]

    def test_every_cell_is_filled_and_never_shorter_with_depth(self):
        for s in auto_length.STREETS:
            for c in auto_length.CURVATURES:
                col = self.table[(s, c)]
                self.assertEqual(len(col), len(auto_length.DEPTHS))
                self.assertEqual(col, sorted(col), (s, c))
                for v in col:
                    self.assertEqual(v % 2, 0)

    def test_measured_lengths_are_kept(self):
        for s in auto_length.STREETS:
            for c in auto_length.CURVATURES:
                for i, d in enumerate(auto_length.DEPTHS):
                    m = self.measured(s, c, d)
                    if m is not None:
                        # kept, unless a shallower depth needed more
                        self.assertGreaterEqual(self.table[(s, c)][i], m)
                        if i == 0 or self.table[(s, c)][i - 1] <= m:
                            self.assertEqual(self.table[(s, c)][i], m, (s, c, d))

    def test_extrapolated_cells_are_the_refused_ones_and_past_100m(self):
        for (s, c), ds in self.extra.items():
            for d in ds:
                self.assertIsNone(self.measured(s, c, d), (s, c, d))
                self.assertGreater(self.table[(s, c)][d - auto_length.DEPTHS[0]], 100, (s, c, d))

    def test_the_documented_extrapolations(self):
        # curvature 5 on the 0.40 line: A = up2(1.875 D / 0.4)
        self.assertEqual(self.table[(1, 5)][22 - 13], 104)
        self.assertEqual(self.table[(1, 5)][25 - 13], 118)
        self.assertEqual(self.table[(1, 4)][24 - 13], 102)
        self.assertEqual(self.table[(1, 4)][25 - 13], 106)
        # street 4, curvature 1, off the line: B goes on from the measured
        self.assertEqual(self.table[(4, 1)][20 - 13], 102)
        self.assertEqual(self.table[(4, 1)][25 - 13], 112)

    def test_up2(self):
        self.assertEqual(auto_length.up2(60), 60)
        self.assertEqual(auto_length.up2(60.0000000001), 60)
        self.assertEqual(auto_length.up2(60.1), 62)
        self.assertEqual(auto_length.up2(61), 62)

    def test_a_refusal_above_a_measured_depth_is_an_error(self):
        rows = dict(self.rows)
        rows[(3, 3, 14)] = None
        with self.assertRaises(ValueError):
            auto_length.build(rows)

    def test_the_data_rows_cover_the_grid_once(self):
        self.assertEqual(len(self.rows), 8 * 5 * 13)
        with tempfile.TemporaryDirectory() as tmp:
            os.makedirs(os.path.join(tmp, "tools", "data"))
            src = os.path.join(ROOT, auto_length.DATA)
            with open(src, encoding="utf-8") as f:
                lines = [l for l in f if l.strip()]
            dst = os.path.join(tmp, auto_length.DATA)
            # a row missing
            with open(dst, "w", encoding="utf-8") as f:
                f.writelines(lines[1:])
            with self.assertRaises(ValueError):
                auto_length.read_rows(tmp)
            # a row twice
            with open(dst, "w", encoding="utf-8") as f:
                f.writelines(lines + lines[:1])
            with self.assertRaises(ValueError):
                auto_length.read_rows(tmp)
            # blank lines are skipped
            with open(dst, "w", encoding="utf-8") as f:
                f.writelines(lines + ["\n"])
            self.assertEqual(len(auto_length.read_rows(tmp)), 520)


if __name__ == "__main__":
    unittest.main()
