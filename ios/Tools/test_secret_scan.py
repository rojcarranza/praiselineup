#!/usr/bin/env python3
"""Tests for secret_scan.py, the project's secret scan.

Intent (PLS-125 item 10, the captain's words): "Scan each push for keys and passwords before it
leaves this Mac. A test server password was printed once already (PLS-56)." So the cases are the
shapes of secrets this project handles (Apple sign-in key, Infisical, GitHub, Postgres URL, Spotify
client secret) plus lines the project really has that must not trip the scan.

Everything runs in scratch git repositories. Secret-shaped values are built from pieces here so
this file does not trip the scan it tests. Run with: python3 ios/Tools/test_secret_scan.py
"""

import os
import subprocess
import sys
import tempfile
import unittest

SCAN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "secret_scan.py")

# Built from pieces: the scan reads this file's added lines too.
PEM_HEAD = "-----BEGIN " + "PRIVATE KEY-----"
GITHUB = "gh" + "p_" + "aB3dE5gH7jK9mN1pQ3sT5vW7yZ9bC1eF3hJ5"
AWS = "AKIA" + "IOSFODNN7EXAMPLE"
DB_URL = "postgres://app:" + "Xk29fQ7vLm4Rt8Zp" + "@db.example.neon.tech/songs"
INFISICAL = "st." + "0123456789abcdef0123456789abcdef"
SPOTIFY = "client_secret = \"" + "9f8a7b6c5d4e3f2a1b0c9d8e7f6a5b4c" + "\""


def run(*args, cwd, check=True):
    return subprocess.run(args, cwd=cwd, capture_output=True, text=True, check=check)


class SecretScanTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = self.tmp.name
        env = {"GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"}
        self.env = {**os.environ, **env}
        run("git", "init", "-q", "-b", "main", cwd=self.repo)
        run("git", "config", "user.email", "t@example.com", cwd=self.repo)
        run("git", "config", "user.name", "t", cwd=self.repo)
        self.commit({"README.md": "hello\n"}, "base")
        run("git", "checkout", "-q", "-b", "feature", cwd=self.repo)

    def tearDown(self):
        self.tmp.cleanup()

    def commit(self, files, message):
        for name, text in files.items():
            path = os.path.join(self.repo, name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w") as handle:
                handle.write(text)
        run("git", "add", "-A", cwd=self.repo)
        run("git", "commit", "-q", "-m", message, cwd=self.repo)

    def scan(self, *extra):
        # `main` is the default branch here, as `origin/main` is in a gate run.
        return subprocess.run([sys.executable, SCAN, *extra], cwd=self.repo, capture_output=True, text=True, env=self.env)

    def assertFound(self, result, rule):
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("[" + rule + "]", result.stdout)

    def assertNeverPrints(self, result, secret):
        # Not even in the first-four-characters form beyond four characters.
        self.assertNotIn(secret, result.stdout + result.stderr)
        self.assertNotIn(secret[:8], result.stdout + result.stderr)

    def test_clean_branch_passes(self):
        self.commit({"a.swift": "let name = \"Worship Lineup\"\n"}, "clean")
        result = self.scan()
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_private_key_block_is_found(self):
        self.commit({"keys.txt": PEM_HEAD + "\nMIGHAgEAMBMGByqGSM49\n"}, "key")
        self.assertFound(self.scan(), "private-key")

    def test_token_shapes_are_found_and_never_printed(self):
        for rule, text, secret in [
            ("github-token", "token: %s" % GITHUB, GITHUB),
            ("aws-access-key", "id %s" % AWS, AWS),
            ("infisical-token", "INFISICAL_TOKEN=%s" % INFISICAL, INFISICAL),
            ("url-password", "let url = \"%s\"" % DB_URL, "Xk29fQ7vLm4Rt8Zp"),
            ("secret-assignment", SPOTIFY, "9f8a7b6c5d4e3f2a1b0c9d8e7f6a5b4c"),
        ]:
            with self.subTest(rule=rule):
                run("git", "checkout", "-q", "-B", "feature", "main", cwd=self.repo)
                self.commit({"f.txt": text + "\n"}, rule)
                result = self.scan()
                self.assertFound(result, rule)
                self.assertNeverPrints(result, secret)
                self.assertIn("f.txt:1", result.stdout)

    def test_secret_added_then_removed_in_the_same_push_is_still_found(self):
        self.commit({"f.txt": "token: %s\n" % GITHUB}, "oops")
        self.commit({"f.txt": "token: removed\n"}, "remove it")
        self.assertFound(self.scan(), "github-token")

    def test_secret_already_on_the_default_branch_is_not_this_push(self):
        run("git", "checkout", "-q", "main", cwd=self.repo)
        self.commit({"old.txt": "token: %s\n" % GITHUB}, "old")
        run("git", "checkout", "-q", "feature", cwd=self.repo)
        run("git", "rebase", "-q", "main", cwd=self.repo)
        self.commit({"new.txt": "fine\n"}, "new")
        self.assertEqual(self.scan().returncode, 0)
        self.assertFound(self.scan("--all"), "github-token")

    def test_key_and_env_files_are_found_by_name(self):
        self.commit({"AuthKey_ABC123.p8": "x\n", "server/.env": "A=b\n", ".env.example": "A=\n"}, "files")
        result = self.scan()
        self.assertFound(result, "forbidden-file")
        self.assertIn("AuthKey_ABC123.p8", result.stdout)
        self.assertIn("server/.env", result.stdout)
        self.assertNotIn(".env.example", result.stdout)

    def test_files_with_unusual_names_are_still_scanned(self):
        # Git quotes some names in diff headers; a scan that loses the name would skip the file.
        self.commit({"caf\u00e9.txt": "token: %s\n" % GITHUB, "a b.txt": "token: %s\n" % GITHUB, 'q"uote.txt': "token: %s\n" % GITHUB}, "names")
        result = self.scan()
        self.assertFound(result, "github-token")
        self.assertEqual(result.stdout.count("[github-token]"), 3, result.stdout)

    def test_added_line_that_looks_like_a_file_header_hides_nothing(self):
        # A line `++ x` is shown as `+++ x` in the diff; the secret after it must still be found.
        self.commit({"f.txt": "++ x\ntoken: %s\n" % GITHUB}, "tricky")
        result = self.scan()
        self.assertFound(result, "github-token")
        self.assertIn("f.txt:2", result.stdout)

    def test_binary_key_file_is_found_by_name(self):
        path = os.path.join(self.repo, "cert.p12")
        with open(path, "wb") as handle:
            handle.write(bytes(range(256)))
        run("git", "add", "-A", cwd=self.repo)
        run("git", "commit", "-q", "-m", "binary", cwd=self.repo)
        self.assertFound(self.scan(), "forbidden-file")

    def test_password_that_starts_like_a_placeholder_word_is_found(self):
        # The PLS-56 leak was a test server password.
        self.commit({"f.txt": "url: postgres://app:" + "TestServer2024x" + "@host/db\n"}, "test server")
        self.assertFound(self.scan(), "url-password")

    def test_assignment_value_that_starts_like_a_placeholder_word_is_found(self):
        self.commit({"f.txt": 'password = "' + "TestServer2024x" + '"\n'}, "assignment")
        self.assertFound(self.scan(), "secret-assignment")

    def test_secret_far_into_a_very_long_line_is_found(self):
        self.commit({"min.js": "var a=1;" * 600 + "token: %s\n" % GITHUB}, "minified")
        self.assertFound(self.scan(), "github-token")

    def test_unicode_line_separator_in_a_line_hides_nothing(self):
        # str.splitlines would cut the line at U+2028 and form feed and lose the text after it.
        self.commit({"f.txt": "x\u2028y\x0c token: %s\n" % GITHUB}, "separators")
        result = self.scan()
        self.assertFound(result, "github-token")
        self.assertIn("f.txt:1", result.stdout)

    def test_lone_carriage_return_in_a_line_hides_nothing(self):
        with open(os.path.join(self.repo, "f.txt"), "wb") as handle:
            handle.write(b"x\rtoken: " + GITHUB.encode() + b"\n")
        run("git", "add", "-A", cwd=self.repo)
        run("git", "commit", "-q", "-m", "cr", cwd=self.repo)
        self.assertFound(self.scan(), "github-token")

    def test_file_git_treats_as_binary_is_still_scanned(self):
        with open(os.path.join(self.repo, "blob.dat"), "wb") as handle:
            handle.write(b"\x00\x01 token: " + GITHUB.encode() + b"\n")
        run("git", "add", "-A", cwd=self.repo)
        run("git", "commit", "-q", "-m", "nul", cwd=self.repo)
        self.assertFound(self.scan(), "github-token")

    def test_dotted_random_value_is_not_taken_for_a_code_reference(self):
        self.commit({"f.txt": 'password = "' + "aB3dE5gH7jK9.mN1pQ3sT5vW7" + '"\n'}, "dotted")
        self.assertFound(self.scan(), "secret-assignment")

    def test_quoted_name_with_wide_characters_does_not_crash(self):
        self.commit({'q"\u6f22\u00e9.txt': "token: %s\n" % GITHUB}, "wide name")
        result = self.scan()
        self.assertFound(result, "github-token")
        self.assertIn('q"\u6f22\u00e9.txt', result.stdout)

    def test_key_file_can_be_accepted_by_fingerprint(self):
        self.commit({"public.pem": "certificate\n"}, "cert")
        found = self.scan()
        self.assertFound(found, "forbidden-file")
        fingerprint = found.stdout.split("fingerprint ")[1].split()[0]
        self.commit({".secret-scan-allow": "forbidden-file %s  # public certificate\n" % fingerprint}, "allow")
        self.assertEqual(self.scan().returncode, 0)

    def test_real_secret_that_starts_with_a_template_character_is_found(self):
        self.commit({"f.txt": 'password = "$' + "Xk29fQ7vLm4Rt8Zp" + '"\nsecret = "%' + "aB3dE5gH7jK9mN1" + '"\n'}, "dollar")
        result = self.scan()
        self.assertFound(result, "secret-assignment")
        self.assertEqual(result.stdout.count("[secret-assignment]"), 2, result.stdout)

    def test_user_git_config_cannot_hide_files(self):
        # diff.noprefix and diff.mnemonicPrefix change the header names; the scan must still read them.
        run("git", "config", "diff.noprefix", "true", cwd=self.repo)
        self.commit({"f.txt": "token: %s\n" % GITHUB}, "oops")
        self.assertFound(self.scan(), "github-token")

    def test_lines_this_project_really_has_do_not_trip_it(self):
        lines = [
            "PL_SPOTIFY_CLIENT_ID = ",
            "TEST_DATABASE_URL=\"postgres://pe:pe@localhost:55432/$DB\" swift test",
            "let token = try await session.refreshToken()",
            "static let secretKey = ProcessInfo.processInfo.environment[\"PL_JWT_SECRET\"]",
            "func revokeToken(appleRefreshToken: String)",
            "var password: String = \"\"",
            "let apiKey = Secrets.apiKey",
            'password = "${DB_PASSWORD_FROM_ENV_FILE}"',
            "token = <your-long-api-token-here>",
            "guard let token = req.headers.bearerAuthorization?.token,",
            "infisical run --projectId 4629619f-7f76-42b5-b5e7-b1d139449c3d --env staging -- deploy",
            "sha256: 3b7e72b1c2d4f5a60718293a4b5c6d7e8f9a0b1c2d3e4f5061728394a5b6c7d8",
        ]
        self.commit({"ok.txt": "\n".join(lines) + "\n"}, "fine")
        result = self.scan()
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_inline_marker_and_allowlist_accept_a_finding(self):
        self.commit({"f.txt": "token: %s  # secret-scan:allow\n" % GITHUB}, "marker")
        self.assertEqual(self.scan().returncode, 0)
        self.commit({"g.txt": "token: %s\n" % GITHUB}, "needs allowlist")
        found = self.scan()
        self.assertFound(found, "github-token")
        fingerprint = found.stdout.split("fingerprint ")[1].split()[0]
        self.commit({".secret-scan-allow": "github-token %s  # docs example\n" % fingerprint}, "allow")
        self.assertEqual(self.scan().returncode, 0)

    def test_first_push_with_no_default_branch_scans_everything(self):
        run("git", "branch", "-q", "-m", "main", "other", cwd=self.repo)
        self.commit({"f.txt": "token: %s\n" % GITHUB}, "oops")
        self.assertFound(self.scan(), "github-token")


if __name__ == "__main__":
    unittest.main()
