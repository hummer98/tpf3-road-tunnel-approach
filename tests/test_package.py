"""Tests for tools/package.py: python3 -m unittest discover -s tests"""
import json
import os
import sys
import tempfile
import unittest
import zipfile
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "tools"))
import package  # noqa: E402


def write(path, text=""):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


class PackageTest(unittest.TestCase):
    # README, LICENSE, docs/, tests/ and tools/ stay in the repository; the
    # game's validation rejects LICENSE (no allowed extension), so pin what
    # the zip may contain
    def test_release_holds_only_the_mod_files(self):
        names = [name for _, name in package.files_to_pack()]
        want = ["mod.json", "strings.json", "_metadata/modinfo.json",
                "content/road_tunnel_ramp/ramp.con.lua",
                "content/road_tunnel_ramp/median.con.lua",
                "content/road_tunnel_ramp/walls/aom_wall_box.msh",
                "content/road_tunnel_ramp/walls/aom_wall_box.msh.blob",
                "content/road_tunnel_ramp/walls/aom_slab_box.msh",
                "content/road_tunnel_ramp/walls/aom_slab_box.msh.blob",
                "content/road_tunnel_ramp/walls/aom_strip_box.msh",
                "content/road_tunnel_ramp/walls/aom_strip_box.msh.blob",
                "content/road_tunnel_ramp/walls/wall.mdl",
                "content/road_tunnel_ramp/walls/slab.mdl",
                "content/road_tunnel_ramp/walls/strip.mdl",
                # kept for saves made before the mod's own box (their
                # model table names it)
                "content/road_tunnel_ramp/walls/concrete.mdl",
                "content/road_tunnel_ramp/streets/median_side_r.street_template.lua",
                "content/road_tunnel_ramp/streets/median_country_side_r.street_template.lua",
                "content/gui/rtr_grade.script.lua",
                # the lines, and the script build 40456 calls for them
                "content/gui/rtr_proposal.script.lua",
                "content/road_tunnel_ramp/ramp_geometry.lua",
                "content/road_tunnel_ramp/median_geometry.lua",
                # the mod setting Initial portal cover length (mod.json
                # runScript and the module it requires)
                "content/mod.script.lua",
                "content/road_tunnel_ramp/cover_setting.lua",
                # Tram track Right / Left on the flat approach: the game
                # script that lays it again after the build, and its module
                "content/rtr_approach_tram.gs.lua",
                "content/rtr_approach_tram.script.lua",
                "content/road_tunnel_ramp/approach_tram.lua",
                # the length and depth keys' step (1.4)
                "content/road_tunnel_ramp/param_step.script.lua",
                # the length slider's Auto table (1.4, tools/auto_length.py)
                "content/road_tunnel_ramp/auto_length.lua",
                # the settings panel in the approach's window (1.5): the
                # plugin's resource, its script, the model and the tunnels
                "content/gui/rtr_settings.res.lua",
                "content/gui/rtr_settings.script.lua",
                "content/road_tunnel_ramp/settings_panel.lua",
                "content/road_tunnel_ramp/tunnel_type.lua"]
        # the cover is shot in game after the code is ready; until then
        # check() refuses to build (test_missing_cover_stops_...), so a
        # release can never go out without it
        if os.path.isfile(os.path.join(package.ROOT, "_metadata", "0.png")):
            want.append("_metadata/0.png")
        for name in want:
            self.assertIn(name, names)
        # the median's fork / merge game script went (2026-11-24): the
        # player joins the side streets
        for gone in ("content/rtr_median_close.gs.lua",
                     "content/rtr_median_close.script.lua",
                     "content/road_tunnel_ramp/median_close.lua"):
            self.assertNotIn(gone, names)
        # the ground slopes' Auto went with the ground slope settings
        # (1.5.0): the shape no longer reads the ground
        self.assertNotIn("content/road_tunnel_ramp/ground_auto.lua", names)
        # the wall mesh and material borrowed from Enivia's Railway Tunnel
        # Approach went (2026-11-24): the mod's own box replaces them
        # (concrete.mdl stays by name, on the box: tests/test_wall_models.py)
        for gone in ("wall.msh", "wall.msh.blob", "concrete_albedo.dds",
                     "concrete_mga.dds", "concrete.mtl"):
            self.assertNotIn("content/road_tunnel_ramp/walls/" + gone, names)
        for name in names:
            self.assertTrue(name in ("mod.json", "strings.json")
                            or name.startswith(("content/", "_metadata/")),
                            name)
            # mod.io refuses an upload with .py files in it, and the game's
            # validator keeps .md off the consoles
            self.assertFalse(name.endswith((".py", ".pyc", ".md")), name)
            # the test streets went before 1.0.0
            self.assertNotIn("/streets/test_", name)

    def test_cover_and_metadata_are_packed_backups_are_not(self):
        with tempfile.TemporaryDirectory() as root:
            for rel in ("mod.json", "strings.json", "content/a.lua",
                        "content/a.lua~", "content/.b.swp",
                        "_metadata/modinfo.json", "_metadata/0.png",
                        "docs/x.md", "LICENSE", "README.md", "CHANGELOG.md",
                        "VERSION"):
                write(os.path.join(root, rel))
            with mock.patch.object(package, "ROOT", root):
                names = sorted(name for _, name in package.files_to_pack())
        self.assertEqual(names, ["_metadata/0.png", "_metadata/modinfo.json",
                                 "content/a.lua", "mod.json", "strings.json"])

    def test_build_writes_the_packed_files_at_the_zip_root(self):
        # tools/release.py builds dist/<modId>-vX.Y.Z.zip through build()
        with tempfile.TemporaryDirectory() as root:
            for rel in ("mod.json", "strings.json", "content/a.lua",
                        "_metadata/0.png", "CHANGELOG.md", "VERSION"):
                write(os.path.join(root, rel), rel)
            out = os.path.join(root, "dist", "m-v1.0.0.zip")
            os.makedirs(os.path.dirname(out))
            names = package.build(root, out)
            with zipfile.ZipFile(out) as z:
                self.assertEqual(sorted(z.namelist()), sorted(names))
                self.assertEqual(z.read("content/a.lua"), b"content/a.lua")
            self.assertEqual(sorted(names), ["_metadata/0.png",
                                             "content/a.lua", "mod.json",
                                             "strings.json"])
            self.assertEqual(sorted(os.listdir(os.path.dirname(out))),
                             ["m-v1.0.0.zip"], "no .part left behind")

    def test_check_reports_failures_as_an_error_not_an_exit(self):
        # tools/release.py puts its files back on a PreflightError
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, "mod.json"), "{")
            with self.assertRaisesRegex(package.PreflightError, "mod.json"):
                package.check(root)

    def test_missing_cover_stops_before_the_tests_run(self):
        # the in-game uploader refuses a mod without a cover
        with tempfile.TemporaryDirectory() as root:
            for rel in ("mod.json", "strings.json", "_metadata/modinfo.json"):
                write(os.path.join(root, rel), "{}")
            with mock.patch.object(package, "ROOT", root), \
                    mock.patch.object(package.subprocess, "run") as run:
                with self.assertRaises(SystemExit) as cm:
                    package.preflight()
            run.assert_not_called()
        self.assertIn("0.png", str(cm.exception.code))

    # mod.io refused the 58-character name with code 13009 (2026-11-22)
    def modinfo(self, **fields):
        info = {"name": "Mod", "summary": "Summary"}
        info.update(fields)
        return {k: v for k, v in info.items() if v is not None}

    def test_modinfo_name_of_50_characters_passes_51_fails(self):
        package.check_modinfo(self.modinfo(name="a" * 50))
        with self.assertRaisesRegex(package.PreflightError,
                                    r"name is 51 characters.*at most 50"):
            package.check_modinfo(self.modinfo(name="a" * 51))

    def test_modinfo_name_counts_characters_not_bytes(self):
        name = "降" * 50
        self.assertGreater(len(name.encode("utf-8")), 50)
        package.check_modinfo(self.modinfo(name=name))

    def test_modinfo_summary_of_250_bytes_passes_251_fails(self):
        package.check_modinfo(self.modinfo(summary="a" * 250))
        with self.assertRaisesRegex(package.PreflightError,
                                    r"summary is 251 bytes.*at most 250"):
            package.check_modinfo(self.modinfo(summary="a" * 251))

    # mod.io cuts the summary by bytes; Japanese is 3 bytes a character
    def test_modinfo_summary_counts_utf8_bytes(self):
        package.check_modinfo(self.modinfo(summary="a" + "降" * 83))  # 250
        with self.assertRaisesRegex(package.PreflightError,
                                    r"summary is 252 bytes.*at most 250"):
            package.check_modinfo(self.modinfo(summary="降" * 84))  # 84 chars

    def test_modinfo_name_and_summary_must_be_non_empty_strings(self):
        for fields in ({"name": None}, {"name": 5}, {"name": ""},
                       {"summary": None}, {"summary": ["x"]}):
            with self.assertRaisesRegex(package.PreflightError,
                                        "must be a non-empty string"):
                package.check_modinfo(self.modinfo(**fields))
        with self.assertRaises(package.PreflightError):
            package.check_modinfo([])

    def test_long_name_stops_check_before_the_tests_run(self):
        with tempfile.TemporaryDirectory() as root:
            for rel in ("mod.json", "strings.json", "_metadata/0.png"):
                write(os.path.join(root, rel), "{}")
            write(os.path.join(root, "_metadata", "modinfo.json"),
                  '{"name": "%s", "summary": "s"}' % ("a" * 58))
            with mock.patch.object(package.subprocess, "run") as run:
                with self.assertRaisesRegex(package.PreflightError,
                                            "name is 58"):
                    package.check(root)
            run.assert_not_called()

    def test_repo_modinfo_is_within_the_limits(self):
        with open(os.path.join(package.ROOT, "_metadata", "modinfo.json"),
                  encoding="utf-8") as f:
            package.check_modinfo(json.load(f))


if __name__ == "__main__":
    unittest.main()
