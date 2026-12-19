#!/opt/homebrew/bin/python3
"""Browser helpers: GUI PATH safety, Helium/multi-browser extensions & native messaging."""

import json
import os
from pathlib import Path
import struct
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
BIN = ROOT / "local/bin"


class BrowserHelpersTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.stub = self.home / "bin"
        self.stub.mkdir()
        python = self.stub / "python3"
        python.write_text("#!/bin/sh\necho unexpected PATH Python >&2\nexit 73\n")
        python.chmod(0o755)
        self.apps = self.home / "Applications"
        self.apps.mkdir()
        self.app_support = self.home / "Library/Application Support"
        self.app_support.mkdir(parents=True)
        self.env = dict(
            os.environ,
            HOME=str(self.home),
            PATH=f"{self.stub}:/usr/bin:/bin",
            CHROME_APPS_DIR=str(self.apps),
            CHROME_APP_SUPPORT_DIR=str(self.app_support),
        )

    def run_helper(self, name, *args, input_bytes=b"", extra_env=None):
        env = dict(self.env, **(extra_env or {}))
        return subprocess.run(
            [str(BIN / name), *args],
            env=env,
            input=input_bytes,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=10,
        )

    def test_native_host_handles_browser_eof_with_bare_path(self):
        result = self.run_helper("chromium-native-host")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, b"")

    def test_native_host_recognizes_both_copy_url_extension_ids(self):
        # Use stub pbcopy and mac-notify to prove both unpacked and v4.6 CRX IDs
        # route to copy-url mode without touching the real clipboard.
        clip_file = self.home / "clip.txt"
        pbcopy = self.stub / "pbcopy"
        pbcopy.write_text(f"#!/bin/sh\ncat > '{clip_file}'\n")
        pbcopy.chmod(0o755)
        local_bin = self.home / ".local/bin"
        local_bin.mkdir(parents=True)
        notify = local_bin / "mac-notify"
        notify.write_text("#!/bin/sh\nexit 0\n")
        notify.chmod(0o755)

        payload = json.dumps({"url": "https://example.com/v46"}).encode("utf-8")
        framed = struct.pack("@I", len(payload)) + payload

        for eid in (
            "bgpiichlckmfanooecilcjemknkcpngb",
            "aakndbfnmnahdggmjaipjfobeemaelkm",
        ):
            with self.subTest(eid=eid):
                clip_file.unlink(missing_ok=True)
                # Prepend stub to the host's hardcoded PATH via ~/.local/bin/pbcopy
                (local_bin / "pbcopy").write_text(f"#!/bin/sh\ncat > '{clip_file}'\n")
                (local_bin / "pbcopy").chmod(0o755)
                result = self.run_helper(
                    "chromium-native-host",
                    f"chrome-extension://{eid}/",
                    input_bytes=framed,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(clip_file.read_text(), "https://example.com/v46")
                (length,) = struct.unpack("@I", result.stdout[:4])
                self.assertEqual(json.loads(result.stdout[4 : 4 + length]), {"ok": True})

    def test_list_reads_staged_manifest_with_bare_path(self):
        extensions = self.home / "extensions"
        extension = extensions / "copy-url"
        extension.mkdir(parents=True)
        (extension / "manifest.json").write_text(json.dumps({"name": "Copy URL"}))
        result = self.run_helper(
            "chrome-extensions", "list", extra_env={"CHROME_EXT_DIR": str(extensions)}
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(b"Copy URL", result.stdout)

    def test_verify_reads_helium_secure_preferences_and_warns_on_missing_nmh(self):
        profile = self.app_support / "net.imput.helium/Default"
        profile.mkdir(parents=True)
        (profile / "Secure Preferences").write_text(json.dumps({
            "extensions": {"settings": {
                "dedjgknigfeelejglamclffonmophnfl": {
                    "path": "/Users/alex/.config/omarchy-mac/extensions/yt-dlp"
                }
            }}
        }))
        result = self.run_helper("chrome-extensions", "verify")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(b"LOADED in Helium (Default): Download Video", result.stdout)
        self.assertIn(b"WARN: Helium: missing/stale NativeMessagingHosts", result.stdout)
        self.assertIn(b"STATUS=loaded", result.stdout)

    def test_sync_installs_extensions_and_native_hosts_for_helium_and_chrome(self):
        # Helium installed as app, Chrome present as profile dir.
        (self.apps / "Helium.app").mkdir()
        (self.app_support / "Google/Chrome/Default").mkdir(parents=True)
        staged = self.home / "staged-extensions"
        host_bin = str(self.home / ".local/bin/chromium-native-host")
        extra = {
            "CHROME_EXT_DIR": str(staged),
            "CHROME_EXT_SRC": str(ROOT / "config/chromium/extensions"),
            "CHROME_NMH_SRC": str(ROOT / "config/chromium/native-messaging-hosts"),
            "CHROME_NATIVE_HOST_BIN": host_bin,
        }
        r1 = self.run_helper("chrome-extensions", "sync", extra_env=extra)
        self.assertEqual(r1.returncode, 0, r1.stderr)
        self.assertTrue((staged / "yt-dlp/manifest.json").is_file())
        self.assertTrue((staged / "copy-url/manifest.json").is_file())

        for sub in ("net.imput.helium", "Google/Chrome"):
            for name, expected_ids in (
                ("com.omarchy.copy_url.json", (
                    "chrome-extension://bgpiichlckmfanooecilcjemknkcpngb/",
                    "chrome-extension://aakndbfnmnahdggmjaipjfobeemaelkm/",
                )),
                ("com.omarchy.ytdlp.json", (
                    "chrome-extension://dedjgknigfeelejglamclffonmophnfl/",
                    "chrome-extension://dmacfjpbijooagncjdakpklcmepkejom/",
                )),
            ):
                manifest = self.app_support / sub / "NativeMessagingHosts" / name
                self.assertTrue(manifest.is_file(), f"missing {manifest}")
                data = json.loads(manifest.read_text())
                self.assertEqual(data["path"], host_bin)
                self.assertNotIn("/Users/alex/", data["path"])
                for origin in expected_ids:
                    self.assertIn(origin, data["allowed_origins"])

        # Idempotent second sync reports already up to date.
        r2 = self.run_helper("chrome-extensions", "sync", extra_env=extra)
        self.assertEqual(r2.returncode, 0, r2.stderr)
        self.assertIn(b"extensions already up to date", r2.stdout)

        # Verify clears the NMH warning once hosts are synced.
        (self.app_support / "net.imput.helium/Default").mkdir(parents=True)
        (self.app_support / "net.imput.helium/Default/Secure Preferences").write_text(
            json.dumps({
                "extensions": {"settings": {
                    "aakndbfnmnahdggmjaipjfobeemaelkm": {"manifest": {"name": "Copy URL"}}
                }}
            })
        )
        r3 = self.run_helper("chrome-extensions", "verify", extra_env=extra)
        self.assertEqual(r3.returncode, 0, r3.stderr)
        self.assertIn(b"LOADED in Helium (Default): Copy URL", r3.stdout)
        self.assertNotIn(b"WARN: Helium", r3.stdout)

    def test_verify_reads_fixture_profile_with_bare_path(self):
        profile = self.app_support / "Google/Chrome/Default"
        profile.mkdir(parents=True)
        (profile / "Preferences").write_text(json.dumps({
            "extensions": {"settings": {
                "bgpiichlckmfanooecilcjemknkcpngb": {"manifest": {"name": "Copy URL"}}
            }}
        }))
        result = self.run_helper("chrome-extensions", "verify")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(b"STATUS=loaded", result.stdout)

    def test_webdl_uses_helium_cookies_by_default(self):
        # Stub yt-dlp to record --cookies-from-browser argument and exit cleanly with no video.
        log = self.home / "ytdlp.args"
        yt = self.stub / "yt-dlp"
        yt.write_text(f"#!/bin/sh\nprintf '%s\\n' \"$@\" >> '{log}'\nexit 0\n")
        yt.chmod(0o755)
        local_bin = self.home / ".local/bin"
        local_bin.mkdir(parents=True)
        notify = local_bin / "mac-notify"
        notify.write_text("#!/bin/sh\nexit 0\n")
        notify.chmod(0o755)
        r = self.run_helper(
            "webdl",
            "https://example.com/video",
            extra_env={
                "OMARCHY_YTDLP_DIR": str(self.home / "Movies"),
                "OMARCHY_BROWSER": "",
            },
        )
        self.assertEqual(r.returncode, 0, r.stderr)
        args = log.read_text().splitlines()
        self.assertIn("--cookies-from-browser", args)
        idx = args.index("--cookies-from-browser")
        self.assertEqual(
            args[idx + 1],
            f"chromium:{self.home}/Library/Application Support/net.imput.helium",
        )


    def test_webdl_uses_safari_cookies_when_safari_is_default(self):
        log = self.home / "ytdlp.args"
        yt = self.stub / "yt-dlp"
        yt.write_text(f"#!/bin/sh\nprintf '%s\\n' \"$@\" >> '{log}'\nexit 0\n")
        yt.chmod(0o755)
        local_bin = self.home / ".local/bin"
        local_bin.mkdir(parents=True)
        notify = local_bin / "mac-notify"
        notify.write_text("#!/bin/sh\nexit 0\n")
        notify.chmod(0o755)
        import plistlib
        ls = self.home / "Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist"
        ls.parent.mkdir(parents=True)
        ls.write_bytes(plistlib.dumps({"LSHandlers": [
            {"LSHandlerURLScheme": "https", "LSHandlerRoleAll": "com.apple.Safari"}]}))
        r = self.run_helper(
            "webdl",
            "https://example.com/video",
            extra_env={
                "OMARCHY_YTDLP_DIR": str(self.home / "Movies"),
                "OMARCHY_BROWSER": "",
            },
        )
        self.assertEqual(r.returncode, 0, r.stderr)
        args = log.read_text().splitlines()
        idx = args.index("--cookies-from-browser")
        self.assertEqual(args[idx + 1], "safari")

    def webplay(self, *args):
        # A stub `open` records what webplay hands to LaunchServices, so no
        # IINA window opens. PATH stays bare, as under Raycast or the Dock.
        log = self.home / "open.args"
        log.unlink(missing_ok=True)
        opener = self.stub / "open"
        opener.write_text(f"#!/bin/sh\nprintf '%s\\n' \"$@\" >> '{log}'\n")
        opener.chmod(0o755)
        r = self.run_helper("webplay", *args, extra_env={"WEBPLAY_OPEN_BIN": str(opener)})
        return r, (log.read_text().splitlines() if log.exists() else [])

    def test_webplay_hands_the_whole_url_to_the_running_iina(self):
        from urllib.parse import parse_qs, urlsplit
        url = "https://www.youtube.com/watch?v=aqz-KE-bpKQ&t=60s&list=PL x"
        r, opened = self.webplay(url)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(len(opened), 1, opened)
        sent = urlsplit(opened[0])
        self.assertEqual((sent.scheme, sent.netloc), ("iina", "open"))
        # The page's own ? and & stay inside url=, not split into IINA's options.
        self.assertEqual(parse_qs(sent.query), {"url": [url]})

    def test_webplay_takes_the_selected_tab_and_refuses_other_schemes(self):
        browser_url = self.stub / "browser-url"
        browser_url.write_text("#!/bin/sh\nprintf 'https://vimeo.com/76979871'\n")
        browser_url.chmod(0o755)
        r, opened = self.webplay()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(opened, ["iina://open?url=https%3A%2F%2Fvimeo.com%2F76979871"])
        for bad in ("ftp://example.com/x", "file:///etc/passwd", "javascript:alert(1)"):
            with self.subTest(url=bad):
                r, opened = self.webplay(bad)
                self.assertNotEqual(r.returncode, 0)
                self.assertEqual(opened, [])
        browser_url.write_text("#!/bin/sh\nexit 1\n")
        r, opened = self.webplay()
        self.assertNotEqual(r.returncode, 0)
        self.assertIn(b"No URL", r.stderr)
        self.assertEqual(opened, [])

if __name__ == "__main__":
    unittest.main()
