"""The release login of release.py upload (PLS-912): its own Infisical machine login and the App Store Connect key it reads.

The login is a Universal Auth machine identity, read-only on two Infisical projects: the app's (the three client ids) and a separate
one that holds the App Store Connect team key. Infinitary's secret-approval card hands its two values to one upload run as environment
variables, which is the captain's one tap; without them the run has no key for Apple, so a hand run falls back to the person's own
`infisical login` and Xcode's Apple account. The values and the token never go on a command line and are never printed. The key's text is
written to a mode 600 file in the upload's own temporary folder, which the upload removes when it ends.
"""

import os
import re
import subprocess

LOGIN_KEYS = ("INFISICAL_UNIVERSAL_AUTH_CLIENT_ID", "INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET")
# Not a secret, but the upload needs it with the login; the release task keeps it in Infinitary's Secrets beside the two values.
ASC_PROJECT_VAR = "PL_ASC_INFISICAL_PROJECT_ID"
INFISICAL_DOMAIN = "https://eu.infisical.com"
ASC_ENV = "prod"
ASC_P8, ASC_KEY_ID, ASC_ISSUER = "ASC_KEY_P8", "ASC_KEY_ID", "ASC_ISSUER_ID"
KEY_ID = re.compile(r"^[A-Z0-9]{10}$")
ISSUER_ID = re.compile(r"^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$")
P8_HEAD = "-----BEGIN PRIVATE KEY-----"  # secret-scan:allow the marker a key starts with, not a key


def _error(text):
    import release  # release imports this module, so it is read when needed
    return release.ReleaseError(text)


def login_from_environ(environ):
    """(login, project) from the upload's environment, or (None, None) for a hand run. One of the two values, or no project id,
    is a mistake worth a message, not a quiet fall back to a hand run."""
    required = (*LOGIN_KEYS, ASC_PROJECT_VAR)
    if not any(environ.get(key) for key in required):
        return None, None
    missing = [key for key in required if not environ.get(key)]
    if missing:
        raise _error(f"the release login is incomplete, {', '.join(missing)} is not set; nothing was built or uploaded (docs/SECRETS.md)")
    return {key: environ[key] for key in LOGIN_KEYS}, environ[ASC_PROJECT_VAR]


def session_env(login, base=None):
    """The environment infisical runs in with an access token for the release login; the login's own values stay out of it."""
    import release
    env = {k: v for k, v in (os.environ if base is None else base).items() if k not in LOGIN_KEYS}
    env["INFISICAL_DOMAIN"] = INFISICAL_DOMAIN
    try:
        done = subprocess.run(["infisical", "login", "--method=universal-auth", "--plain", "--silent"], stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, env=dict(env, **login))
    except OSError as e:
        raise _error(f"the release login could not be used: infisical cannot be run ({e.strerror}); nothing was built or uploaded")
    token = done.stdout.strip()
    if done.returncode != 0 or not token or "\n" in token:
        said = release.infisical_said(done.stderr, done.returncode)
        raise _error(f"Infisical refused the release login ({said}); nothing was built or uploaded (docs/SECRETS.md)")
    env["INFISICAL_TOKEN"] = token
    return env


def _secret(env, project, key):
    import release
    done = subprocess.run(["infisical", "secrets", "get", key, "--projectId", project, "--env", ASC_ENV, "--plain", "--silent"],
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, env=env)
    value = done.stdout.strip()
    if done.returncode != 0 or not value:
        said = release.infisical_said(done.stderr, done.returncode) if done.returncode else f"{key} is empty"
        raise _error(f"the App Store Connect key could not be read from Infisical ({key}: {said}); nothing was uploaded and nothing "
                     "was tagged (docs/SECRETS.md)")
    return value


def write_asc_key(env, project, folder):
    """Fetch the App Store Connect team key and write its .p8 into `folder` (mode 600, the folder 700). Returns (path, key id,
    issuer id), which are the three xcodebuild options -authenticationKeyPath, -authenticationKeyID and -authenticationKeyIssuerID."""
    p8 = _secret(env, project, ASC_P8)
    key_id = _secret(env, project, ASC_KEY_ID)
    issuer = _secret(env, project, ASC_ISSUER)
    if not p8.startswith(P8_HEAD):
        raise _error(f"{ASC_P8} in Infisical is not an App Store Connect private key (.p8 text); nothing was uploaded and nothing was tagged")
    if not KEY_ID.match(key_id) or not ISSUER_ID.match(issuer):
        raise _error(f"{ASC_KEY_ID} or {ASC_ISSUER} in Infisical is not shaped like Apple's (10 letters and digits; a UUID); "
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
