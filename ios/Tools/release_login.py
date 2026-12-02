"""The release login of release.py upload (PLS-912): its own Infisical machine login and the App Store Connect key it reads.

The login is a Universal Auth machine identity, read-only on two Infisical projects: the app's (the three client ids) and a separate
one that holds the App Store Connect team key. Infinitary's secret-approval card hands its two values to one upload run as environment
variables, which is the captain's one tap; without them the run has no key for Apple, so a hand run falls back to the person's own
`infisical login` and Xcode's Apple account. The values and the token never go on a command line and are never printed. The key's text is
written to a mode 600 file in the upload's own temporary folder, which the upload removes when it ends.
"""

import os
import re
import shutil
import subprocess
import tempfile

LOGIN_KEYS = ("INFISICAL_UNIVERSAL_AUTH_CLIENT_ID", "INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET")
# Not a secret, but the upload needs it with the login; the release task keeps it in Infinitary's Secrets beside the two values.
ASC_PROJECT_VAR = "PL_ASC_INFISICAL_PROJECT_ID"
INFISICAL_DOMAIN = "https://eu.infisical.com"
ASC_ENV = "prod"
ASC_P8, ASC_KEY_ID, ASC_ISSUER = "ASC_API_KEY_P8", "ASC_API_KEY_ID", "ASC_API_ISSUER_ID"
KEY_ID = re.compile(r"^[A-Z0-9]{10}$")
ISSUER_ID = re.compile(r"^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$")
P8_HEAD = "-----BEGIN PRIVATE KEY-----"  # secret-scan:allow the marker a key starts with, not a key; baseline:allow-secret


class ReleaseError(Exception):
    """release.py's one error class, defined here so that release.py run as a script and this module share it."""


def infisical_said(output, code):
    """The one line of a failed Infisical command, or of a writer around it, that says why. Infisical CLI 0.45.15 ends a request its
    server refused with a line pointing to its support chat, after the line `Message: <reason>`, and puts a refused machine login's
    reason inside one long line as [message="<reason>"]; otherwise the last line says why. None of these holds a value."""
    lines = output.strip().splitlines()
    for line in reversed(lines):
        if line.startswith("Message: "):
            return line[len("Message: "):]
        found = re.search(r'\[message="([^"]*)"\]', line)
        if found:
            return found.group(1)
    return lines[-1] if lines else f"exit {code}"


def token_env(login, base, whose, advice):
    """`base` with an INFISICAL_TOKEN for a machine login (`login`: its two LOGIN_KEYS values), which the `infisical` calls of the
    upload and the nightly read; the login's values stay out of the result, so nothing started later holds them. `whose` names the login
    in the one-line refusal and `advice` ends it. The values go to `infisical` only in its environment, never on its command line."""
    env = {k: v for k, v in base.items() if k not in LOGIN_KEYS}
    env["INFISICAL_DOMAIN"] = INFISICAL_DOMAIN
    try:
        done = subprocess.run(["infisical", "login", "--method=universal-auth", "--plain", "--silent"], stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, env=dict(env, **login))
    except OSError as e:
        raise ReleaseError(f"{whose} could not be used: infisical cannot be run ({e.strerror}); {advice}")
    token = done.stdout.strip()
    if done.returncode != 0 or not token or "\n" in token:
        raise ReleaseError(f"Infisical refused {whose} ({infisical_said(done.stderr, done.returncode)}); {advice}")
    env["INFISICAL_TOKEN"] = token
    return env


def login_from_environ(environ):
    """(login, project) from the upload's environment, or (None, None) for a hand run. One of the two values, or no project id,
    is a mistake worth a message, not a quiet fall back to a hand run."""
    required = (*LOGIN_KEYS, ASC_PROJECT_VAR)
    if not any(environ.get(key) for key in required):
        return None, None
    missing = [key for key in required if not environ.get(key)]
    if missing:
        raise ReleaseError(f"the release login is incomplete, {', '.join(missing)} is not set; nothing was built or uploaded (docs/SECRETS.md)")
    return {key: environ[key] for key in LOGIN_KEYS}, environ[ASC_PROJECT_VAR]


def session_env(login):
    return token_env(login, os.environ, "the release login",
                     "nothing was built or uploaded (docs/SECRETS.md)")


def _secret(env, project, key):
    done = subprocess.run(["infisical", "secrets", "get", key, "--projectId", project, "--env", ASC_ENV, "--plain", "--silent"],
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, env=env)
    value = done.stdout.strip()
    if done.returncode != 0 or not value:
        said = infisical_said(done.stderr, done.returncode) if done.returncode else f"{key} is empty"
        raise ReleaseError(f"the App Store Connect key could not be read from Infisical ({key}: {said}); nothing was uploaded and nothing "
                     "was tagged (docs/SECRETS.md)")
    return value


def write_asc_key(env, project, folder):
    """Fetch the App Store Connect team key and write its .p8 into `folder` (mode 600, the folder 700). Returns (path, key id,
    issuer id), which are the three xcodebuild options -authenticationKeyPath, -authenticationKeyID and -authenticationKeyIssuerID."""
    p8 = _secret(env, project, ASC_P8)
    key_id = _secret(env, project, ASC_KEY_ID)
    issuer = _secret(env, project, ASC_ISSUER)
    if not p8.startswith(P8_HEAD):
        raise ReleaseError(f"{ASC_P8} in Infisical is not an App Store Connect private key (.p8 text); nothing was uploaded and nothing was tagged")
    if not KEY_ID.match(key_id) or not ISSUER_ID.match(issuer):
        raise ReleaseError(f"{ASC_KEY_ID} or {ASC_ISSUER} in Infisical is not shaped like Apple's (10 letters and digits; a UUID); "
                     "nothing was uploaded and nothing was tagged")
    os.makedirs(folder, mode=0o700, exist_ok=True)
    path = os.path.join(folder, f"AuthKey_{key_id}.p8")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(p8 + "\n")
    return path, key_id, issuer


def key_options(key):
    path, key_id, issuer = key
    return ["-authenticationKeyPath", path, "-authenticationKeyID", key_id, "-authenticationKeyIssuerID", issuer]


UPLOAD_FOLDER = "praiselineup-upload-"


def upload_folder_prefix():
    """The prefix of this process's upload folder; the process id says whose it is, so a later upload can tell a dead run's key from a live one's."""
    return f"{UPLOAD_FOLDER}{os.getpid()}-"


def remove_stale_keys():
    """Remove the key folder of an earlier upload whose process has ended (killed before it could clean up); a running upload's stays."""
    root = tempfile.gettempdir()
    for name in os.listdir(root):
        pid = name[len(UPLOAD_FOLDER):].split("-", 1)[0] if name.startswith(UPLOAD_FOLDER) else ""
        if not pid.isdigit():
            continue
        try:
            os.kill(int(pid), 0)
            continue
        except ProcessLookupError:
            pass
        except OSError:  # the process exists but is not ours to signal
            continue
        shutil.rmtree(os.path.join(root, name, "asc"), ignore_errors=True)
