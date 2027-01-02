#!/usr/bin/env python3
"""Tests that PraiseLineup reads in Dutch everywhere (PLS-325, the captain's ask: "multilingual feature where can switch dutch in the app").

Intent: with the phone set to Nederlands, no screen shows an English sentence the Dutch word list has no Dutch for. Three facts are
checked, with no simulator:

1. Every entry of `ios/PraiseLineup/Localizable.xcstrings` that holds letters has a translated Dutch value (or Dutch plural variations),
   unless the entry is on ALLOWED_ENGLISH (sample names and gallery text that stay as they are).
2. Every user-facing text the Swift code passes to a view, a button, an alert or a design-system component is a key of that catalog.
   A text with a value in it (`"Last synced \\(time)"`) is the key with `%@` or `%lld` in its place.
3. A Dutch text that opens with a day or a word in small letters, where the English opens with a verb, gets its capital from `plSentence`.

Texts that are not words (a symbol, a number, an id, a name) are skipped by shape. Anything else that must stay English goes on
ALLOWED_ENGLISH below with its reason. Run with: python3 ios/Tools/test_dutch_words.py
"""

import json
import os
import re
import subprocess
import tempfile
import unittest

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
CATALOG = "ios/PraiseLineup/Localizable.xcstrings"
WIDGET_CATALOG = "ios/PraiseLineupWidget/Localizable.xcstrings"
SHARE_CATALOG = "ios/PraiseLineupShare/Localizable.xcstrings"
SHORTCUTS_CATALOG = "ios/PraiseLineup/AppShortcuts.xcstrings"
# Each catalog and the folder whose Swift it serves (the widget extension has its own). The three local packages ask for words with
# String(localized:), which reads the app's own bundle, so their words are in the app's catalog.
TARGETS = ((CATALOG, "ios/PraiseLineup/"), (CATALOG, "ios/Packages/"), (WIDGET_CATALOG, "ios/PraiseLineupWidget/"), (SHARE_CATALOG, "ios/PraiseLineupShare/"))

# Files whose words stay English: the owner-only admin page (PLS-325 spec), the design-system gallery and its samples (a catalogue
# for the team, not a screen a member reaches), the test builds' group.
ALLOWED_FILES = ("ios/PraiseLineup/Screens/OwnerAdminScreen.swift", "ios/PraiseLineup/Screens/GalleryScreen.swift",
                 "ios/PraiseLineup/Screens/GallerySamples.swift")
# Package targets only the tests and the push check link (ios/Packages/Domain/Package.swift): their messages reach no screen.
TEST_HELPERS = ("ios/Packages/Domain/Sources/SongForms/",)
# Catalog entries that need no Dutch: a name or sample that is the same in both languages, or not a word.
ALLOWED_ENGLISH = {
    "Elevated card on linen.", "Outline card.", "Tint card, for notes like the capo explanation.",  # the gallery's samples
    # The widget's preview songs: song titles are never translated.
    "Amazing Grace", "How Great Thou Art", "Come Thou Fount", "It Is Well",
    # Sample songs, artists, people and places the app seeds (the starter songs, the sample groups and the demo recordings), the
    # placeholders that show a name as an example, parse patterns and the test launch's own data.
    "Me", "Great Is Thy Faithfulness", "Thomas Chisholm", "House of the Rising Sun", "Traditional", "Wayfaring Stranger (my version)",
    "Holy, Holy, Holy", "Reginald Heber", "Robert Robinson", "Be Thou My Vision", "Traditional Irish", "Horatio Spafford",
    "It Is Well with My Soul", "John Newton", "Wayfaring Stranger", "Scarborough Fair", "Down to the River to Pray",
    "Hillsong Worship", "Who You Say I Am", "Hillsong UNITED", "Oceans (Where Feet May Fail)", "Living Hope", "Phil Wickham, Brian Johnson", "New Mercies", "Older Songs", "Demo recording", "Linked recording", "Demo backing tracks", "Demo instrumentals",
    "\\(\u2022) (Low Key - E - Performance Backing Track)", "\\(\u2022) (Medium Key - G - Performance Backing Track)", "\\(\u2022) (Instrumental)", "New Life Church", "The Wanderers", "De Kroeg, Utrecht",
    # The song the server refused in the test launch (`-plState notSent=1`).
    "Abide with Me", "Henry Francis Lyte",
    # The note the sample band's rehearsal setlist (`-plState band=1,rehearsalSetlist=1`) gives Be Thou My Vision.
    "Try it in E for Lotte. Brushes all the way through.",
    # The light theme picker's type sample: two letters that show the theme's ink, not a word.
    "Aa",
    # The same-name test launch's two sample posts (`repro=same-name`), each written by a teammate in the test group.
    "See you Sunday", "Thank you all for tonight",
    # The moved-note test launch's two sample notes (`seedMovedNote`), each written by the person on the phone.
    "build here", "watch my left hand",
    # The church event the server refused in the test launch (`-plState events=solo-refused-member`).
    "Prayer night", "Side chapel",
    # The debug-only `-plTimingReadout` element's label (`settled:...|charts:...`), which only a UI test reads.
    "settled:",
    "typed", "verse", "pdf", "My song \\(\u2022)", "cho", "Terms of Use", "open.spotify.com/track/\u2026",
}
# Files whose sentences are shown wherever they are written: the server's error messages, the import and the music services' messages.
MESSAGE_FILES = ("ios/PraiseLineup/Account/APIClient.swift", "ios/PraiseLineup/Import/SongImport.swift", "ios/PraiseLineup/Import/SongSelectPDF.swift",
                 "ios/PraiseLineup/Listen/SpotifyPlayback.swift", "ios/PraiseLineup/Listen/SpotifyAccount.swift", "ios/PraiseLineup/Listen/AppleMusicPlayback.swift",
                 "ios/PraiseLineup/Listen/ListenStrip.swift", "ios/PraiseLineup/Listen/ListenSheet.swift", "ios/PraiseLineup/Listen/RecordingSession.swift",
                 "ios/PraiseLineup/Purchase/PlusModel.swift", "ios/PraiseLineup/Purchase/PlusStorefront.swift")
# What the server writes in its six pushes (backend Sources/App/Push.swift), as whole sentences per post kind and date kind. The app's
# catalog holds each with its Dutch; the server sends it as a loc-key with the group's name as the one argument (PLS-325 piece 2).
NOTIFICATION_TEXTS = (
    "New announcement in %@", "New post in %@", "New note in %@", "Setlist published for %@",
    "Someone can't make the gig in %@", "Someone can't make the rehearsal in %@", "Someone can't make the service in %@",
    "A post was reported in %@", "A note was reported in %@", "Schedule changed for %@", "Rota changed for %@",
)
# The call sites whose first or labelled string is shown to a person.
LABELS = ("title", "subtitle", "detail", "header", "footer", "label", "placeholder", "message", "button", "hint", "prompt", "caption",
          "heading", "help", "helper", "error", "empty", "note", "reason", "summary", "body", "text", "localized")
CALLS = ("Text", "Button", "Label", "Toggle", "TextField", "SecureField", "Section", "navigationTitle", "accessibilityLabel",
         "accessibilityHint", "accessibilityValue", "PLButton", "plLocalizedString", "plLocalized",
         "LocalizedStringKey", "Picker", "Menu", "confirmationDialog", "alert", "detailText")
# Labels whose text is a symbol, an id or a name, not words.
NOT_WORDS = {"icon", "systemName", "systemImage", "name", "id", "symbol", "image", "key", "identifier", "tile"}
# Values Dutch writes in small letters inside a sentence: a word made small, and a day ("zondag 1 november").
SMALL_VALUES = re.compile(r"\blowercased\(\)|\b(?:longDate|shortDate|monthName|whenLine)\b|\brange\.label\(\)")
NESTED = "inside a value"
RAW = re.compile(r'(#+)"(?!"")(.*?)"\1')
INTERPOLATION = re.compile(r"\\\(\u2022\)")
LABELLED = re.compile(r"\b(?:%s):\s*$" % "|".join(LABELS))
LABELLED_ANYWHERE = re.compile(r"\b(?:%s):" % "|".join(LABELS))
CALLED_ANYWHERE = re.compile(r"(?<![\w])(?:%s)\(" % "|".join(CALLS))
CALLED = re.compile(r"(?<![\w])(?:%s)\(\s*$" % "|".join(CALLS))


def literals(text):
    """(offset, text before it, content with each \\(value) as one placeholder) of every one-line string literal in Swift source.

    Strings inside a value are found too (`\\(a ? "x" : "y")`), and comments and multi-line strings are skipped."""
    out = []
    i, n = 0, len(text)

    def string(i):
        """Reads the literal that opens at text[i]; returns (index after it, content)."""
        j, content = i + 1, ""
        while j < n and text[j] != '"':
            if text[j] == "\\" and j + 1 < n and text[j + 1] == "(":
                depth, k = 1, j + 2
                while k < n and depth:
                    if text[k] == '"':
                        k, inner = string(k)
                        if inner is not None:
                            out.append((j, NESTED, inner))
                        continue
                    depth += (text[k] == "(") - (text[k] == ")")
                    k += 1
                content += "\\(\u2022)"
                j = k
            elif text[j] == "\\":
                content += text[j:j + 2]
                j += 2
            elif text[j] == "\n":
                return j, None
            else:
                content += text[j]
                j += 1
        return j + 1, content

    while i < n:
        c = text[i]
        if text.startswith("//", i):
            i = text.find("\n", i) if text.find("\n", i) >= 0 else n
        elif text.startswith("/*", i):
            i = text.find("*/", i) + 2 if text.find("*/", i) >= 0 else n
        elif text.startswith('\"\"\"', i):
            i = text.find('\"\"\"', i + 3) + 3 if text.find('\"\"\"', i + 3) >= 0 else n
        elif raw := RAW.match(text, i):  # #"..."#, as in a pattern: a backslash and a quote inside are plain text, so \( opens no value
            out.append((i, text[max(0, i - 60):i], raw[2]))
            i = raw.end()
        elif c == '"':
            start = i
            i, content = string(i)
            if content is not None:
                out.append((start, text[max(0, start - 60):start], content))
        else:
            i += 1
    return out


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as fh:
        return fh.read()


def catalog(path=CATALOG):
    return json.loads(read(path))["strings"]


def has_dutch(entry):
    loc = entry.get("localizations", {}).get("nl")
    if not loc:
        return False
    if "stringUnit" in loc:
        return loc["stringUnit"].get("state") == "translated" and bool(loc["stringUnit"].get("value"))
    plural = loc.get("variations", {}).get("plural", {})
    return bool(plural) and all(v.get("stringUnit", {}).get("value") for v in plural.values())


def has_words(key):
    """A catalog key with two letters in a row once its %@ and %lld are taken out."""
    return bool(re.search(r"[A-Za-z]{2,}", re.sub(r"%(\d+\$)?l{0,2}[@dfsi]", "", key)))


def is_words(text):
    """A text a person reads: two or more letters in a row once the values are taken out, not an id, path or symbol name."""
    bare = INTERPOLATION.sub("", text)
    if not re.search(r"[A-Za-z]{2,}", bare):
        return False
    if re.fullmatch(r"[a-z0-9]+([-_.][a-z0-9]+)+", bare) or re.fullmatch(r"[a-z][a-z0-9]*(\.[a-z0-9]+)+", bare):
        return False  # an id, a file name or a symbol name
    if bare.startswith(("http", "/", "#", "%")) and " " not in bare:
        return False
    return True


PLACEHOLDER = re.compile(r"%(\d+\$)?l{0,2}[@dfsi]")


def norm(key):
    """A key with every value written the same way, since which of %@ and %lld a value takes depends on its type."""
    return PLACEHOLDER.sub("%v", key)


def keys_for(text):
    """The catalog key of a literal, as `norm` writes it: a value is one %v."""
    text = text.replace("\\\"", "\"").replace("\\n", "\n").replace("\\'", "'")
    text = re.sub(r"\\u\{([0-9A-Fa-f]+)\}", lambda m: chr(int(m.group(1), 16)), text)
    return {INTERPOLATION.sub("%v", text)}


def swift_files(folder="ios/PraiseLineup/"):
    """The folder's Swift files a person's words can come from: a package's own tests (ios/Packages/<package>/Tests) and test helpers
    show nothing."""
    out = subprocess.run(["git", "ls-files", "-z", folder], capture_output=True, check=True, cwd=ROOT).stdout
    return [f for f in out.decode().split("\0") if f.endswith(".swift") and not f.startswith(ALLOWED_FILES + TEST_HELPERS) and "/Tests/" not in f]


def user_facing(path):
    """(line, text) of each literal that shows words: after a label such as `title:`, in a view such as `Text(`, or inside a value."""
    text = read(path)
    found = set()
    for offset, before, content in literals(text):
        if before == NESTED:
            shown = True  # a word chosen inside a sentence ("band" or "church") cannot be translated apart from it
        else:
            shown = bool(LABELLED.search(before) or CALLED.search(before) or re.search(r"\.(?:%s)\(\s*$" % "|".join(c for c in CALLS if c[0].islower()), before))
        if not shown and re.search(r"(?:[?:]|\{)\s*$", before):  # a branch inside a label or view: title: a ? "x" : "y", Text(a.map { "x" } ?? "y")
            line_start = text.rfind("\n", 0, offset) + 1
            # A formatted ternary puts each branch on its own line, and a formatted call puts its first argument under the opening line.
            while line_start > 0 and (
                text[line_start:offset].lstrip().startswith(("?", ":"))
                or text[text.rfind("\n", 0, line_start - 1) + 1 : line_start].rstrip().endswith("(")
            ):
                line_start = text.rfind("\n", 0, line_start - 1) + 1
            line = text[line_start:offset]
            names = re.findall(r"(\w+):", line[line.rfind('"') + 1:])
            shown = bool(LABELLED_ANYWHERE.search(line) or CALLED_ANYWHERE.search(line)) and not (names and names[-1] in NOT_WORDS)
        if not shown and path in MESSAGE_FILES:
            shown = bool(re.search(r"[a-z]{2,} [a-z]{2,}", content)) and content[:1].isupper()
        if shown:
            found.add((text.count("\n", 0, offset) + 1, content))
    return sorted(found)


class DutchWords(unittest.TestCase):
    def test_every_catalog_entry_with_words_has_dutch(self):
        missing = []
        for path in (CATALOG, WIDGET_CATALOG, SHORTCUTS_CATALOG):
            missing += [f"{path}: {k}" for k, v in catalog(path).items()
                        if has_words(k) and k not in ALLOWED_ENGLISH and not has_dutch(v)]
        self.assertEqual(missing, [], "catalog entries with no Dutch")

    def test_every_user_facing_text_is_in_the_catalog(self):
        missing = []
        for path_of_catalog, folder in TARGETS:
            known = {norm(k) for k in catalog(path_of_catalog)}
            for path in swift_files(folder):
                for line, text in user_facing(path):
                    if is_words(text) and not (keys_for(text) & known) and text not in ALLOWED_ENGLISH:
                        missing.append(f"{path}:{line}: {text}")
        self.assertEqual(missing, [], "texts the Dutch word list never sees: add each to its Localizable.xcstrings with its Dutch")

    def test_the_app_uses_no_test_helper_the_check_skips(self):
        """Intent: a test helper stays out of the check only while no screen can show its texts."""
        names = "|".join(folder.rstrip("/").rsplit("/", 1)[-1] for folder in TEST_HELPERS)
        uses = [path for _, folder in TARGETS for path in swift_files(folder) if re.search(rf"(?m)^[^/\n]*\bimport\b.*\b(?:{names})\b", read(path))]
        self.assertEqual(uses, [], "app code that imports a test helper: take the helper off TEST_HELPERS, so its texts need Dutch")

    def test_the_notification_texts_the_server_sends_are_in_the_catalog_with_dutch(self):
        known = catalog()
        for key in NOTIFICATION_TEXTS:
            self.assertTrue(has_dutch(known.get(key, {})), f"notification text without Dutch: {key}")

    def test_a_dutch_text_that_opens_with_a_small_word_gets_its_capital(self):
        """Intent: "Open gig" is "Optreden openen" in Dutch, never "optreden openen". Dutch puts the verb last, so a text that opens with a
        verb in English opens with its value there. A day or a word put in small letters takes its capital from plSentence."""
        texts = {k: v["localizations"]["nl"]["stringUnit"]["value"] for k, v in catalog().items()
                 if "stringUnit" in v.get("localizations", {}).get("nl", {})}
        opens_with_value = [k for k, dutch in texts.items() if re.match(PLACEHOLDER, dutch) and not re.match(PLACEHOLDER, k)]
        small, seen = [], 0
        for key in opens_with_value:
            first, *rest = [re.escape(part) for part in re.split(r"%(?:\d+\$)?l{0,2}[@dfsi]", key)]
            written = re.compile(r'"%s\\\(([^"\n]*?)\)%s"' % (first, r"\\\([^\"\n]*?\)".join(rest)))
            for path in swift_files():
                text = read(path)
                for use in written.finditer(text):
                    if SMALL_VALUES.search(use[1]):
                        seen += 1
                        if not text[:use.start()].endswith("plSentence(String(localized: "):
                            small.append(f"{path}:{text.count(chr(10), 0, use.start()) + 1}: {use[0]}")
        self.assertEqual(small, [], "Dutch texts that start with a small letter: wrap each in plSentence(String(localized: ...))")
        self.assertGreater(seen, 0, "the check found no such text, so it reads the code wrongly")

    def test_the_check_sees_a_formatted_ternary_and_call(self):
        source = (
            "struct V {\n"
            "    var body: some View {\n"
            "        Text(\n"
            "            on\n"
            '                ? "Switched on for everyone."\n'
            '                : "Switched off for everyone.")\n'
            "        confirmationDialog(\n"
            '            on ? "Turn it off?" : "Turn it on?",\n'
            "            isPresented: $shown)\n"
            "    }\n"
            "}\n"
        )
        with tempfile.NamedTemporaryFile("w", suffix=".swift", delete=False) as fh:
            fh.write(source)
        try:
            texts = {text for _, text in user_facing(fh.name)}
        finally:
            os.unlink(fh.name)
        self.assertEqual(texts, {"Switched on for everyone.", "Switched off for everyone.", "Turn it off?", "Turn it on?"})

    def test_the_check_sees_a_missing_text(self):
        self.assertTrue(is_words("Sign in"))
        self.assertFalse(is_words("chevron-right"))
        self.assertEqual(keys_for("Last synced \\(\u2022)"), {norm("Last synced %lld")})
        self.assertFalse(has_dutch({"localizations": {"nl": {"stringUnit": {"state": "new", "value": ""}}}}))
        self.assertEqual([t for _, _, t in literals('Text("Hello \\(a ? "x" : "y")")')], ["x", "y", "Hello \\(\u2022)"])

    def test_the_check_reads_a_raw_string_as_it_is_written(self):
        """Intent: a pattern of the import is not words a person reads; this line of PictureMarks.swift once failed the check above."""
        line = """if matches(token, #"^\\(\\.?/[A-G][#b]?$"#), let slash = token.firstIndex(of: "/") { return "C" + token[slash...] }"""
        self.assertEqual([t for _, _, t in literals(line)], ["^\\(\\.?/[A-G][#b]?$", "/", "C"])


if __name__ == "__main__":
    unittest.main()
