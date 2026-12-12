"""The approach length's range in the texts: python3 -m unittest discover -s tests

The lower end lives in ramp_geometry.lua (APPROACH_MIN). 1.2.2 offered 2m,
and a 60m ramp with a 2m approach crashed the game on placing (joined to a
short street's side as a T), so the slider now starts higher. The README and the mod.io description state
the range in words; these tests keep them on the constant, so changing it
fails here until the texts follow.
"""
import os
import re
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


def approach_range():
    m = re.search(r"^M\.APPROACH_MIN,\s*M\.APPROACH_MAX,\s*M\.APPROACH_DEFAULT\s*=\s*(\d+),\s*(\d+),\s*(\d+)",
                  read("content/road_tunnel_ramp/ramp_geometry.lua"), re.M)
    assert m, "APPROACH_MIN line in ramp_geometry.lua"
    return tuple(int(g) for g in m.groups())


class ApproachTextTest(unittest.TestCase):
    def test_above_the_crashing_2m(self):
        lo, hi, default = approach_range()
        self.assertGreater(lo, 2)
        # 1.2.3's 4m (and 5m) could not be built anywhere; 6m could (2026-12-12)
        self.assertGreaterEqual(lo, 6)
        self.assertEqual(lo % 2, 0)  # the slider's 2m steps reach the initial 20m
        self.assertLessEqual(lo, default)
        self.assertEqual((default, hi), (20, 50))

    def test_texts_state_the_range(self):
        lo, hi, _ = approach_range()
        readme = read("README.md")
        modio = read("docs/modio_description.md")
        for text, want in ((readme, "| %d–%d m in 2 m steps" % (lo, hi)),
                           (readme, "| %d〜%d m、2 m 刻み" % (lo, hi)),
                           (modio, "approach length %d–%d m" % (lo, hi)),
                           (modio, "手前の道路の長さ %d〜%d m" % (lo, hi))):
            self.assertIn(want, text)
        # no line left with 1.2.2's lower end
        for text in (readme, modio):
            for line in text.splitlines():
                if "pproach length" in line or "手前の道路の長さ" in line:
                    self.assertNotRegex(line, r"(?<!\d)[24]\s*[–〜-]\s*50 m", line)


if __name__ == "__main__":
    unittest.main()
