"""Tests for tools/auto_length.py: python3 -m unittest discover -s tests

The Auto length table (content/road_tunnel_ramp/auto_length.lua) is made
from the measured rows by the tool; these tests hold the shipped file to
the tool's output and the extrapolation to its documented rule.
"""
import io
import os
import re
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
                        # kept, unless a shallower depth needed more or the
                        # edge check lengthened it
                        self.assertGreaterEqual(self.table[(s, c)][i], m)
                        if (s, c, d) in EDGE_MOVED:
                            continue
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


# The lengths 1.4.1's edge check moves: built at exactly 0.400000, refused
# at 19 of 72 headings [measured 2026-12-11, rta140s_e2e_20261211].
EDGE_MOVED = {
    (1, 3, 16): (60, 62), (2, 3, 16): (60, 62), (3, 3, 16): (60, 62),
    (5, 3, 16): (60, 62), (6, 3, 16): (60, 62), (8, 3, 16): (60, 62),
    (8, 1, 16): (50, 52),
}


def lua_lengths(path):
    """{(street, C): [lengths by depth]} read from an auto_length.lua."""
    with open(path, encoding="utf-8") as f:
        text = f.read()
    body = text[text.index("M.LENGTH = {"):text.index("M.EXTRAPOLATED")]
    out, street = {}, None
    for line in body.splitlines():
        m = re.match(r"\s*\[(\d+)\] = \{\s*$", line)
        if m:
            street = int(m.group(1))
            continue
        m = re.match(r"\s*\{ ([\d, ]+) \},\s*-- curvature (\d+)", line)
        if m:
            out[(street, int(m.group(2)))] = [int(v) for v in m.group(1).split(", ")]
    return out


class EdgeCheckTest(unittest.TestCase):
    """1.4.1: no Auto length builds an edge at the 0.40 limit."""

    @classmethod
    def setUpClass(cls):
        cls.table, _ = auto_length.build(auto_length.read_rows(ROOT))
        cls.cells = [(s, c, d, cls.table[(s, c)][i]) for (s, c) in cls.table
                     for i, d in enumerate(auto_length.DEPTHS)]
        cls.grades = auto_length.edge_slopes(cls.cells)

    def test_only_the_seven_lengths_differ_from_1_4_0(self):
        old = lua_lengths(os.path.join(ROOT, "tests", "fixtures", "auto_length_1.4.0.lua"))
        new = lua_lengths(os.path.join(ROOT, auto_length.OUT))
        self.assertEqual(len(old), 40)
        self.assertEqual(set(new), set(old))
        changed, same = {}, 0
        for key in old:
            self.assertEqual(len(new[key]), 13)
            for i, d in enumerate(auto_length.DEPTHS):
                if old[key][i] == new[key][i]:
                    same += 1
                else:
                    changed[key + (d,)] = (old[key][i], new[key][i])
        self.assertEqual(changed, EDGE_MOVED)
        self.assertEqual(same, 520 - 7)

    def test_no_length_builds_an_edge_at_the_limit(self):
        self.assertEqual(len(self.grades), 520)
        steep = {cell: g for cell, g in self.grades.items() if g >= auto_length.EDGE_LIMIT}
        self.assertEqual(steep, {})

    def test_the_seven_were_at_the_limit_and_are_under_it_now(self):
        old = auto_length.edge_slopes([k + (v[0],) for k, v in EDGE_MOVED.items()])
        for cell, g in old.items():
            self.assertAlmostEqual(g, 0.40, places=9, msg=cell)
        for (s, c, d), (_, l) in EDGE_MOVED.items():
            self.assertLess(self.grades[(s, c, d, l)], auto_length.EDGE_LIMIT)

    def test_the_threshold_sits_between_refused_and_taken(self):
        # taken at every heading: 0.39975 (curvature 3, depth 24, 90 m)
        self.assertLess(0.399749895757, auto_length.EDGE_LIMIT)
        self.assertLess(auto_length.EDGE_LIMIT, 0.400000)
        self.assertAlmostEqual(self.grades[(3, 3, 24, 90)], 0.399749895757, places=9)

    def test_edge_check_steps_2m_to_the_shortest_under_the_limit(self):
        dummy = {(1, 1): [40] * 13}

        def slopes(cells):
            # depth 13 is too steep until 46 m; the rest are fine
            return {cell: (0.41 if cell[2] == 13 and cell[3] < 46 else 0.3) for cell in cells}

        table, moved = auto_length.edge_check(dummy, slopes)
        # 46 m at depth 13, and the deeper ones never shorter
        self.assertEqual(table[(1, 1)], [46] * 13)
        self.assertEqual(moved[(1, 1, 13)], (40, 0.41, 46, 0.3))
        self.assertEqual(moved[(1, 1, 14)], (40, 0.3, 46, 0.3))
        self.assertEqual(dummy[(1, 1)], [40] * 13)  # the input is kept

    def test_edge_check_moves_nothing_under_the_limit(self):
        dummy = {(1, 1): list(range(40, 66, 2))}
        table, moved = auto_length.edge_check(dummy, lambda cells: {c: 0.39 for c in cells})
        self.assertEqual(table, dummy)
        self.assertEqual(moved, {})

    def test_edge_check_gives_up_past_the_longest_length(self):
        dummy = {(1, 1): [398] * 13}
        with self.assertRaises(ValueError):
            auto_length.edge_check(dummy, lambda cells: {c: 0.5 for c in cells})


if __name__ == "__main__":
    unittest.main()
