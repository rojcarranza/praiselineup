#!/usr/bin/env python3
"""The launcher tests, under the name the gate on main calls.

The gate reads its test list from main, not from the branch it checks. Until
main's list names test_hot_reload.py, a branch without this file fails the gate;
afterwards nothing calls it.
"""

import unittest

from test_hot_reload import *  # noqa: F403

if __name__ == "__main__":
    unittest.main()
