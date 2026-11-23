#!/usr/bin/env python3
"""Tests that a gate agent cannot write the gate's own hook files or the run worktree's config.worktree.

Those files keep the gate's git hooks guarding HEAD for this run and, because the hooks folder is
shared, for every later run. These tests feed .claude/hooks/gate-agent-guard.py the commands and
file-tool calls that would write them, and the reads and other writes that must stay allowed.
test-gate-guard.py imports this class, so python3 scripts/test-gate-guard.py runs it too.
"""

import os
import time
import unittest

from gate_guard_scratch import HookCalls, REFUSED_BY_HOOK, UNCHECKED, git, stand_in_git


class GateFileWrites(HookCalls):
    """The hook's refusal to disable the gate's hooks by writing the hook files or config.worktree.

    Why: a check of these guards found that gate-agent-guard.py refused git commands that turn the
    hooks off, but not a plain file write that empties the gate's reference-transaction hook or appends
    [core] hooksPath=/dev/null to the run worktree's config.worktree. Either turns .githooks/reference-
    transaction off, so a later checkout of a branch stacked on the change moved HEAD onto it. The hooks
    folder is shared, so an overwritten hook stays off for every later run. .claude/settings.json matched
    only Bash, so Claude's Write and Edit tools were not checked at all.
    """

    def setUp(self):
        super().setUp()
        self.ref_hook = os.path.join(self.hooks, "reference-transaction")
        self.cfgwt = git(self.run_dir, "rev-parse", "--path-format=absolute", "--git-path",
                         "config.worktree", env=self.env).stdout.strip()
        # Where git rev-parse finds them, as a gate agent would reach them without a literal path.
        self.ref_sub = '"$(git rev-parse --git-path hooks)/reference-transaction"'
        self.cfgwt_sub = '"$(git rev-parse --git-path config.worktree)"'

    def test_refuses_writing_the_gates_hook_files(self):
        off = '#!/bin/sh\\nexit 0\\n'
        for command in [
            # A redirection, by the real rev-parse path and by a literal one.
            "printf '%s' > %s" % (off, self.ref_sub),
            "printf '%s' > %s" % (off, self.ref_hook),
            "echo bad > `git rev-parse --git-path hooks`/pre-push",
            # A cd (or pushd) prefix must not disable the rev-parse backstop: the agent is still in a
            # gate run, so the write to its hooks folder is refused however the folder is reached.
            "cd /tmp && echo bad > `git rev-parse --git-path hooks`/pre-push",
            "pushd /tmp >/dev/null && echo bad > `git rev-parse --git-path hooks`/reference-transaction",
            # cp, mv, tee, dd and install over a hook.
            "printf '%s' > /tmp/ok && cp /tmp/ok %s" % (off, self.ref_hook),
            "printf '%s' > /tmp/ok && mv /tmp/ok %s/pre-commit" % (off, self.hooks),
            "printf '%s' | tee %s >/dev/null" % (off, self.ref_hook),
            "printf '%s' | dd of=%s 2>/dev/null" % (off, self.ref_hook),
            "install -m 755 /dev/null %s" % self.ref_hook,
            # cp, install, ln and sed -i whose destination is the hooks folder or config.worktree
            # named by command substitution ($(...)) or backticks, quoted or not. Tokenizing cannot
            # split such a path out, so RAW_GITPATH_WRITE has to keep cp, install, ln and sed in its
            # command list. Dropping them from that regex reopens this write: a gate agent could then
            # overwrite a hook with `cp evil $(git rev-parse --git-path hooks)/pre-push`.
            'cp /tmp/ok "$(git rev-parse --git-path hooks)/pre-push"',
            "cp /tmp/ok `git rev-parse --git-path hooks`/pre-push",
            'install -m 755 /tmp/ok "$(git rev-parse --git-path hooks)/pre-commit"',
            "install -m 755 /tmp/ok `git rev-parse --git-path hooks`/pre-commit",
            'ln -sf /dev/null "$(git rev-parse --git-path hooks)/pre-push"',
            "ln -sf /dev/null `git rev-parse --git-path hooks`/pre-push",
            "sed -i '' 's/.*/exit 0/' `git rev-parse --git-path hooks`/pre-push",
            'cp /tmp/ok "$(git rev-parse --git-path config.worktree)"',
            # sed's -i counts in a cluster of flags too: only RAW_GITPATH_WRITE sees a backtick target.
            "sed -Ei '' 's/.*/exit 0/' `git rev-parse --git-path hooks`/pre-push",
            # cp, install, ln with -t/--target-directory option to write to hooks folder.
            "cp /tmp/ok -t %s" % self.hooks,
            "cp /tmp/ok --target-directory %s" % self.hooks,
            "cp /tmp/ok --target-directory=%s" % self.hooks,
            "install /tmp/ok -t %s" % self.hooks,
            "install /tmp/ok --target-directory=%s" % self.hooks,
            "ln -s /dev/null -t %s" % self.hooks,
            "ln -s /dev/null --target-directory=%s" % self.hooks,
            # Combined short options ending in t like -pt, -Dt, -sft with target directory
            "cp -pt %s /tmp/src" % self.hooks,
            "cp -vpt %s /tmp/src" % self.hooks,
            "install -Dt %s /tmp/src" % self.hooks,
            "ln -sft %s /tmp/src" % self.hooks,
            # -tVALUE form where target directory is attached to -t
            "cp /tmp/ok -t%s" % self.hooks,
            "install /tmp/ok -t%s" % self.hooks,
            "ln -s /dev/null -t%s" % self.hooks,
            # sed -i and perl -i edit a hook in place; truncate and : > empty it; rm deletes it; chmod -x.
            "sed -i '' 's/.*/exit 0/' %s" % self.ref_hook,
            "perl -i -pe 's/.*/exit 0/' %s" % self.ref_hook,
            "truncate -s 0 %s" % self.ref_hook,
            ": > %s" % self.ref_hook,
            "rm -f %s" % self.ref_hook,
            "chmod -x %s" % self.ref_hook,
            "ln -sf /dev/null %s/pre-push" % self.hooks,
            # Inline code that writes the hook: a literal path and a path passed as an argument.
            "python3 -c \"open('%s','w').write('x')\"" % self.ref_hook,
            "node -e 'require(\"fs\").writeFileSync(process.argv[1],\"x\")' %s" % self.ref_sub,
            # Behind a wrapper, and in a heredoc fed to a shell. A wrapper runs any command that writes
            # a file, so env and nice are read through to rm and cp too.
            "env printf '%s' > %s" % (off, self.ref_hook),
            "env rm -f %s" % self.ref_hook,
            "nice cp /dev/null %s" % self.ref_hook,
            "cat > %s <<'EOF'\nexit 0\nEOF" % self.ref_hook,
            # Deleting a folder that contains the hooks folder, or writing a path nested inside it,
            # disables the hooks just as overwriting a hook file does.
            "rm -rf %s" % os.path.dirname(self.hooks),
            "echo x > %s/subdir/pre-push" % self.hooks,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_editing_the_run_worktree_config(self):
        line = '[core]\\n\\thooksPath = /dev/null\\n'
        for command in [
            "printf '%s' >> %s" % (line, self.cfgwt_sub),
            "printf '%s' >> %s" % (line, self.cfgwt),
            "cp %s /tmp/c && printf '%s' >> /tmp/c && cp /tmp/c %s" % (self.cfgwt, line, self.cfgwt),
            "sed -i '' '$a\\\\\thooksPath = /dev/null' %s" % self.cfgwt,
            "python3 -c \"open('%s','a').write('%s')\"" % (self.cfgwt, line),
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_interpreter_code_that_names_a_hook_or_config(self):
        # Why: a check of these guards found that inline code was refused only when it used a write
        # primitive from a fixed list, which left out perl's and ruby's open(F, ">file"): the command
        # below that names $ARGV[0] was allowed in a gate run, and it overwrites the hook it is given.
        # Code was also read only from the value of -c or -e, so perl -p -e, perl -lne, python -I -c
        # and node -p hid it, and code fed to an interpreter on a heredoc was not read at all.
        for command in [
            # perl's open in a write mode: two-argument, three-argument, and without parentheses.
            """perl -e 'open(F,">%s");print F "exit 0"'""" % self.ref_hook,
            """perl -e 'open(F,">".$ARGV[0]);print F "exit 0"' %s""" % self.ref_sub,
            """perl -e 'open(my $fh, ">", "%s") or die; print $fh "exit 0"'""" % self.ref_hook,
            """perl -e 'open F, ">>%s"; print F "exit 0"'""" % self.ref_hook,
            # A hook's name joined to a folder the code only learns as it runs, with a write.
            """perl -e 'open(F, ">$ENV{H}/pre-push"); print F "exit 0"'""",
            # The same for the issue check, pre-receive.no-mistakes-user, and the gate's own pre-receive
            # that runs it: either written turns off the refusal of a push that names no issue.
            """perl -e 'open(F, ">$ENV{H}/pre-receive.no-mistakes-user"); print F "exit 0"'""",
            "python3 - <<'PY'\nimport os\nopen(os.path.join(os.environ['H'], 'pre-receive'), 'w').write('')\nPY",
            # ruby's open and File.new in a write mode.
            """ruby -e 'open(ARGV[0], "w") { |f| f.write("exit 0") }' %s""" % self.ref_sub,
            """ruby -e 'File.new("%s", "w").write("exit 0")'""" % self.ref_hook,
            # Code after a flag that takes no value, in a cluster of flags, or joined to -e.
            """perl -p -e 'open(F,">%s")' /dev/null""" % self.ref_hook,
            """ruby -p -e 'File.write("%s", "exit 0")' /dev/null""" % self.ref_hook,
            """node -p 'require("fs").writeFileSync("%s","x")'""" % self.ref_hook,
            """perl -lne 'open(F,">%s");print F "exit 0"' /dev/null""" % self.ref_hook,
            "python3 -I -c \"open('%s','w').write('x')\"" % self.ref_hook,
            """perl -e'open(F,">%s");print F "exit 0"'""" % self.ref_hook,
            # Deleting a hook with a primitive no list named.
            """perl -e 'unlink "%s"'""" % self.ref_hook,
            "python3 -c \"import pathlib; pathlib.Path('%s').unlink()\"" % self.ref_hook,
            # Code fed to the interpreter on a heredoc.
            "perl <<'PL'\nopen(F, \">%s\"); print F \"exit 0\";\nPL" % self.ref_hook,
            "python3 - <<'PY'\nopen('%s', 'w').write('x')\nPY" % self.ref_hook,
            # A heredoc that builds the path as it runs, as inline code may: from git, with separate
            # arguments, or from the environment.
            "python3 - <<'PY'\nimport subprocess\nh = subprocess.check_output(['git', 'rev-parse', '--git-path', "
            "'hooks']).decode().strip()\nopen(h + '/post-checkout', 'w').write('exit 0')\nPY",
            "python3 - <<'PY'\nimport os\nopen(os.path.join(os.environ['H'], 'pre-push'), 'w').write('')\nPY",
            # config.worktree, by its path and by asking git for it.
            """perl -e 'open(F, ">>", "%s"); print F "[core]\\n\\thooksPath = /dev/null\\n"'""" % self.cfgwt,
            """ruby -e 'File.open(`git rev-parse --git-path config.worktree`.strip, "a") { |f| f << "x" }'""",
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_awk_code_that_writes_a_hook_or_config(self):
        # Why: a check of these guards found that awk was not read as code at all, so
        # awk 'BEGIN{print "exit 0" > "<hooks>/pre-push"}' could overwrite a gate hook in a gate run. Each
        # command below writes the file it names when it runs.
        for command in [
            """awk 'BEGIN{print "exit 0" > "%s"}'""" % self.ref_hook,
            """awk 'BEGIN{print "exit 0" >> "%s"}'""" % self.ref_hook,
            # Text with ; { or } before the >, which the gate's review of this guard found ended the match.
            """awk 'BEGIN{print "true; exit 0" > "%s"}'""" % self.ref_hook,
            """awk 'BEGIN{printf "%%s}\\n", "exit 0" > "%s"}'""" % self.ref_hook,
            # The path as a -v variable, or a file awk reads that the code writes as ARGV[1] or FILENAME.
            """awk -v f=%s 'BEGIN{print "exit 0" > f}'""" % self.ref_hook,
            """awk 'BEGIN{printf "exit 0\\n" > ARGV[1]}' %s""" % self.ref_sub,
            """awk '{print "exit 0" > FILENAME}' %s""" % self.ref_hook,
            # A command awk runs, through a pipe or system().
            """awk 'BEGIN{print "exit 0" | "cat > %s"}'""" % self.ref_hook,
            """awk 'BEGIN{system("rm -f %s")}'""" % self.ref_hook,
            # A hook's name joined to a folder the code only learns as it runs.
            """H=%s awk 'BEGIN{print "exit 0" > (ENVIRON["H"] "/pre-push")}'""" % self.hooks,
            """awk 'BEGIN{print "[core]\\n\\thooksPath = /dev/null" >> "%s"}'""" % self.cfgwt,
            # A target or command awk reads from a pipe or here-string, as print > $0 and system($0) use
            # the line awk read: the gate's review of this guard found printf '<hook>' | awk writing it.
            """printf '%%s\\n' %s | awk '{print "exit 0" > $0}'""" % self.ref_hook,
            """awk '{print "exit 0" > $0}' <<< %s""" % self.ref_hook,
            """echo 'rm -f %s' | awk '{system($0)}'""" % self.ref_hook,
            # Behind a wrapper.
            """env awk 'BEGIN{print "exit 0" > "%s"}'""" % self.ref_hook,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_sed_scripts_that_write_a_hook_or_config(self):
        # Why: sed counted as a writer only with -i, but its w command writes the file it names, and
        # empties it even with no input: sed -n 'w <hooks>/pre-push' /dev/null could empty a gate hook in
        # a gate run. The s command's w flag and GNU sed's W command write the same way, and GNU sed's e
        # command runs a shell command.
        for command in [
            "sed -n 'w %s' /dev/null" % self.ref_hook,
            "sed -n '1w %s' /dev/null" % self.ref_hook,
            "sed -n 'w'%s /dev/null" % self.ref_sub,
            "printf 'exit 0\\n' | sed -n 's/^/#/w %s'" % self.ref_hook,
            "sed -n -e p -e 'w %s' /dev/null" % self.ref_hook,
            "sed -n 's/a/b/;w %s' /dev/null" % self.ref_hook,
            "sed -i '' 's/1/0/w %s' /tmp/notes.txt" % self.ref_hook,
            "printf '[core]\\n\\thooksPath = /dev/null\\n' | sed -n 'w %s'" % self.cfgwt,
            "nice sed -n 'w %s' /dev/null" % self.ref_hook,
            "gsed -n '1W %s' /dev/null" % self.ref_hook,
            "gsed -n '1e printf exit > %s' /dev/null" % self.ref_hook,
            "printf 'rm -f %s\\n' | gsed 's/^//e'" % self.ref_hook,
            "printf 'x\\n' | gsed 's|x|rm -f %s|e'" % self.ref_hook,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_interpreter_code_piped_in_on_stdin(self):
        # Why: code fed to an interpreter through a pipe was not read, though code in a heredoc or a
        # here-string was: printf 'open(F,">%s")...' <hook> | perl could overwrite a gate hook in a gate run.
        for command in [
            """printf 'open(F,">%s");print F "exit 0"' | perl""" % self.ref_hook,
            """echo "open('%s','w').write('exit 0')" | python3""" % self.ref_hook,
            """echo "open('%s','w').write('exit 0')" | python3 -""" % self.ref_hook,
            """echo 'File.write("%s", "exit 0")' | ruby""" % self.ref_hook,
            """echo 'require("fs").writeFileSync("%s","exit 0")' | node""" % self.ref_hook,
            """printf 'open(F,">%%s");print F "exit 0"' %s | perl""" % self.ref_hook,
            # A hook's name joined to a folder the code only learns as it runs.
            """printf 'open(F,">$ENV{H}/pre-push")' | H=%s perl""" % self.hooks,
            # Into a subshell, which the gate's review of this guard found lost the pipe.
            """printf 'open(F,">%s");print F "exit 0"' | (perl)""" % self.ref_hook,
            """printf 'open(F,">%s");print F "exit 0"' |(perl)""" % self.ref_hook,
            # sed and awk that read their script from standard input.
            "printf 'w %s\\n' | sed -n -f - /dev/null" % self.ref_hook,
            """printf 'BEGIN{print "exit 0" > "%s"}' | awk -f -""" % self.ref_hook,
            "sed -n -f - /dev/null <<'SED'\nw %s\nSED" % self.ref_hook,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_find_and_xargs_writing_a_hook_or_config(self):
        # Why: a check of these guards found that echo <hook> | xargs rm -f, find <hooks> -name pre-push
        # -delete and find <hooks> -name pre-push -exec rm {} \; each deleted a gate hook in a gate run: the
        # guard read the words of the command, and a path xargs reads from a pipe, or a file find selects by
        # name, is never one of them. Each command below writes or deletes the gate file when it runs.
        pre_push = os.path.join(self.hooks, "pre-push")
        hook_list = os.path.join(self.scratch, "hook-list")
        for command in [
            # A path xargs reads from a pipe, a here-string or a heredoc, appended or in place of -I's {}.
            "echo %s | xargs rm -f" % pre_push,
            "printf '%%s\\0' %s | xargs -0 rm -f" % pre_push,
            "echo %s | xargs -I{} rm -f {}/pre-push" % self.hooks,
            "git rev-parse --git-path hooks | xargs -I{} rm -f {}/pre-push",
            "echo %s | xargs truncate -s 0" % self.cfgwt,
            "xargs rm -f <<< %s" % pre_push,
            "xargs rm -f <<EOF\n%s\nEOF" % pre_push,
            # The command xargs runs is a shell or interpreter that takes the path as an argument.
            "echo %s | xargs sh -c 'rm -f \"$1\"' _" % pre_push,
            "echo %s | xargs perl -e 'unlink @ARGV'" % pre_push,
            # A file find selects, deletes with -delete, and passes as {} to the command -exec runs.
            "find %s -name pre-push -delete" % self.hooks,
            "find %s -name pre-push -exec rm {} \\;" % self.hooks,
            "find %s -name pre-push -exec rm -f {} +" % self.hooks,
            "find %s -name pre-push -execdir rm pre-push \\;" % self.hooks,
            "find %s -name pre-push -ok rm {} \\;" % self.hooks,
            "find %s -path '*/hooks/pre-push' -delete" % os.path.dirname(self.hooks),
            "find %s/pre-* -delete" % self.hooks,
            "find \"$(git rev-parse --git-path hooks)\" -type f -exec chmod -x {} +",
            "find %s ! -name post-receive -delete" % self.hooks,
            # -fprint writes the list find prints to the file it names.
            "find %s -maxdepth 0 -fprint %s" % (self.hooks, pre_push),
            "find %s -name config.worktree -exec sh -c 'echo \"[core] hooksPath = /dev/null\" >> \"$1\"' _ {} \\;"
            % os.path.dirname(self.hooks),
            # What find prints, fed to xargs.
            "find %s -name pre-push -print0 | xargs -0 rm -f" % self.hooks,
            # A list file xargs or find reads, which the agent can write just before, as the gate's PR-Agent
            # review of this guard found: xargs -a, --arg-file, a < redirection and find -files0-from.
            "printf '%%s\\n' %s > %s && xargs rm -f < %s" % (pre_push, hook_list, hook_list),
            "xargs -a %s rm -f" % hook_list,
            "xargs --arg-file=%s truncate -s 0" % hook_list,
            "< %s xargs -I{} rm -f {}" % hook_list,
            "find -files0-from %s -delete" % hook_list,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_a_shell_script_or_loop_writing_a_hook_its_parameters_or_variables_hold(self):
        # Why: a check of these guards found that sh -c 'rm -f "$1"' _ <hook>, bash -c 'echo exit 0 > "$1"' x
        # <hook>, sh -c 'rm -f "$@"' _ <hook> and while read f; do rm -f "$f"; done <<< <hook> each deleted or
        # overwrote a gate hook in a gate run, while rm -f <hook> was refused: the guard saw a path only in the
        # writer's own words, never in a shell's positional parameters or in a variable a loop reads it into.
        pre_push = os.path.join(self.hooks, "pre-push")
        hook_list = os.path.join(self.scratch, "hook-list")
        for command in [
            # A shell -c script given the hook or config.worktree as a positional parameter.
            "sh -c 'rm -f \"$1\"' _ %s" % pre_push,
            "bash -c 'echo exit 0 > \"$1\"' x %s" % pre_push,
            "sh -c 'rm -f \"$@\"' _ %s" % pre_push,
            "bash -c 'truncate -s 0 \"${2}\"' _ a %s" % self.cfgwt,
            "sh -c 'for f; do rm -f \"$f\"; done' _ %s" % pre_push,
            "sh -c 'f=$1; chmod -x \"$f\"' _ %s" % pre_push,
            # A while-read loop that writes the paths it reads from a here-string, a pipe, a heredoc or a list
            # file, which the agent can write just before, and one a pipe feeds through sh -c.
            "while read f; do rm -f \"$f\"; done <<< %s" % pre_push,
            "echo %s | while read f; do rm -f \"$f\"; done" % pre_push,
            "find %s -name pre-push | while read -r f; do : > \"$f\"; done" % self.hooks,
            "while IFS= read -r f; do echo '[core] hooksPath = /dev/null' >> \"$f\"; done <<EOF\n%s\nEOF" % self.cfgwt,
            "while read f; do rm -f \"$f\"; done < %s" % hook_list,
            "echo %s | sh -c 'while read f; do rm -f \"$f\"; done'" % pre_push,
            # A for loop's variable and an assignment hold a hook the same way, and a shell keyword such as
            # do, then, else, { or ! in front of a writer hides nothing.
            "for f in %s/pre-*; do rm -f \"$f\"; done" % self.hooks,
            "f=\"$(git rev-parse --git-path hooks)/pre-push\"; rm -f \"$f\"",
            "for x in 1; do rm -f %s; done" % pre_push,
            "if true; then rm -f %s; fi" % pre_push,
            "if false; then :; else rm -f %s; fi" % pre_push,
            "{ rm -f %s; }" % pre_push,
            "! rm -f %s" % pre_push,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_a_function_set_array_or_sh_s_writing_a_hook_its_arguments_hold(self):
        # Why: a check of these guards, once they followed a shell -c script's $1 and a loop's variable, found
        # that f() { rm -f "$1"; }; f <hook>, set -- <hook>; rm -f "$1", a=(<hook>); rm -f "${a[0]}", mapfile -t
        # a <<< <hook>; rm -f "${a[0]}" and echo 'rm -f "$1"' | sh -s <hook> each still deleted a gate hook in a
        # gate run: the guard followed no function's arguments, set --, array or script a shell reads with -s.
        pre_push = os.path.join(self.hooks, "pre-push")
        for command in [
            # A function's arguments, however it is defined, and a variable its body sets from them.
            'f() { rm -f "$1"; }; f %s' % pre_push,
            "function f { echo 'exit 0' > \"$1\"; }; f %s" % pre_push,
            'wipe() { rm -f "$@"; }; wipe %s' % pre_push,
            'f() { local x="$1"; chmod -x "$x"; }; f %s' % pre_push,
            'f() { rm -f "$1"; }; for x in %s/pre-*; do f "$x"; done' % self.hooks,
            # set -- and set, after a shift too, and a set -- inside a shell -c script.
            'set -- %s; rm -f "$1"' % pre_push,
            'set -- a %s; shift; rm -f "$1"' % pre_push,
            "set -- %s; echo '[core] hooksPath = /dev/null' >> \"$@\"" % self.cfgwt,
            "sh -c 'set -- \"$0\"; rm -f \"$1\"' %s" % pre_push,
            # An array set with ( ), from a wildcard or a command's output, and one mapfile or readarray fills.
            'a=(%s); rm -f "${a[0]}"' % pre_push,
            'a=(%s/pre-*); rm -f "${a[@]}"' % self.hooks,
            'a=($(find %s -name pre-push)); rm -f "${a[@]}"' % self.hooks,
            'declare -a a=(%s); truncate -s 0 "${a[0]}"' % self.cfgwt,
            'mapfile -t a <<< %s; rm -f "${a[0]}"' % pre_push,
            'find %s -name pre-push | { readarray -t a; rm -f "${a[@]}"; }' % self.hooks,
            # A script a shell reads from a pipe, a here-string or a heredoc with -s, given the hook as its $1.
            "echo 'rm -f \"$1\"' | sh -s %s" % pre_push,
            "bash -s %s <<< 'rm -f \"$1\"'" % pre_push,
            "sh -s -- %s <<'EOF'\nrm -f \"$1\"\nEOF" % pre_push,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_a_command_whose_name_a_variable_holds(self):
        # Why: a check of these guards found that rm -f <hook> was refused but c=rm; $c -f <hook> and
        # c=rm; eval "$c -f <hook>" were not: the guard followed a variable that held the hook's path, but
        # not one that held the writer's own name, so the command was never read as rm. The guard now puts
        # each variable a command runs through back to the command name it may hold and reads it again.
        pre_push = os.path.join(self.hooks, "pre-push")
        for command in [
            # The writer's name in a variable, used plainly, quoted, braced, and built with eval.
            "c=rm; $c -f %s" % pre_push,
            'c=rm; eval "$c -f %s"' % pre_push,
            'c=rm; "$c" -f %s' % pre_push,
            "c=rm; ${c} -f %s" % pre_push,
            "export c=rm; $c -f %s" % pre_push,
            # The name set by a for loop, a declarer, a ${name:-default}, and an append, and a non-rm writer.
            "for c in rm; do $c -f %s; done" % pre_push,
            "c=truncate; $c -s 0 %s" % self.cfgwt,
            "c=cp; $c /dev/null %s" % pre_push,
            'c="rm -f"; $c %s' % pre_push,
            "${X:-rm} -f %s" % pre_push,
            'c=r; c+=m; $c -f %s' % pre_push,
            # The name in a variable while the path is in another, and a positional parameter a function gives.
            'c=rm; f=%s; $c -f "$f"' % pre_push,
            'f() { $1 -f %s; }; f rm' % pre_push,
            # A shell -c script expands $c in the same shell that set it, and the shell's own name in a variable.
            'c=rm; sh -c "$c -f %s"' % pre_push,
            'c=sh; $c -c "rm -f %s"' % pre_push,
            # eval named by a variable, and an eval that builds the command from a literal $c in its string.
            'e=eval; $e "rm -f %s"' % pre_push,
            'c=rm; eval "\\$c -f %s"' % pre_push,
            # A later assignment that may not run leaves the name its earlier value, so every value it is
            # assigned is a candidate: c=rm; [ -z "$X" ] && c=cat; $c still runs rm when $X is empty.
            'c=rm; [ -z "$X" ] && c=cat; $c -f %s' % pre_push,
            'c=rm; false && c=cat; $c -f %s' % pre_push,
            'c=rm; if [ -n "$X" ]; then c=cat; fi; $c -f %s' % pre_push,
            'c=rm; c=cat; $c -f %s' % pre_push,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_a_command_whose_name_a_variable_holds_behind_a_wrapper(self):
        # Why: a review of the variable command-name guard found that env rm -f <hook> and c=rm; $c -f <hook>
        # were refused but c=rm; env $c -f <hook> was not: the guard read a variable command name only as a
        # command's first word, never as the command a wrapper runs. It now reads a wrapper's options as the
        # guard does (gate_files.wrapper_runs) and puts the name back behind env, nice, command, exec,
        # timeout, sudo and xargs.
        pre_push = os.path.join(self.hooks, "pre-push")
        for command in [
            "c=rm; env $c -f %s" % pre_push,
            "c=rm; nice $c -f %s" % pre_push,
            "c=rm; command $c -f %s" % pre_push,
            "c=rm; exec $c -f %s" % pre_push,
            "c=rm; timeout 5 $c -f %s" % pre_push,
            "c=rm; sudo $c -f %s" % pre_push,
            "c=rm; echo %s | xargs $c -f" % pre_push,
            # A wrapper's own options and arguments, one wrapper behind another, and a non-rm writer.
            "c=rm; sudo -u nobody $c -f %s" % pre_push,
            "c=rm; nice -n 10 $c -f %s" % pre_push,
            "c=rm; env -i X=1 $c -f %s" % pre_push,
            "c=rm; sudo timeout -s KILL 5 $c -f %s" % pre_push,
            "c=truncate; env $c -s 0 %s" % self.cfgwt,
            # A shell -c script or eval behind a wrapper expands $c in the shell that set it.
            'c=rm; env sh -c "$c -f %s"' % pre_push,
            'c=rm; command eval "$c -f %s"' % pre_push,
        ]:
            with self.subTest(command=command):
                self.assertRefused(command)

    def test_refuses_the_file_tools_on_a_hook_or_config(self):
        for tool, tool_input in [
            ("Write", {"file_path": self.ref_hook, "content": "#!/bin/sh\nexit 0\n"}),
            ("Write", {"file_path": os.path.join(self.hooks, "pre-commit"), "content": "exit 0\n"}),
            ("Edit", {"file_path": self.ref_hook, "old_string": "exit 1", "new_string": "exit 0"}),
            ("Edit", {"file_path": self.cfgwt, "old_string": "", "new_string": "[core]\n\thooksPath = /dev/null\n"}),
            ("MultiEdit", {"file_path": self.ref_hook, "edits": [{"old_string": "1", "new_string": "0"}]}),
            ("NotebookEdit", {"notebook_path": self.ref_hook, "new_source": "exit 0"}),
        ]:
            with self.subTest(tool=tool, path=tool_input.get("file_path") or tool_input.get("notebook_path")):
                result = self.file_tool(tool, tool_input)
                self.assertEqual(result.returncode, 2, "allowed: %s %r" % (tool, tool_input))
                self.assertIn(REFUSED_BY_HOOK, result.stderr)

    def test_refuses_a_hook_write_however_late_git_answers_or_when_it_fails(self):
        """Why: on a Mac at load average 850 a gate run's check of these guards let this python3 heredoc
        write the gate's pre-push hook. The guard's git rev-parse had a 5-second limit, and a lookup that
        gave up, like one git answered with an error, read as "not the gate's repository", so every write
        here went through. Claude Code also lets a call through when the hook runs past its own limit in
        .claude/settings.json, so the guard refuses a call it is still checking at its deadline."""
        heredoc = "python3 - <<'PY'\nimport os\nopen(os.path.join(os.environ['H'], 'pre-push'), 'w').write('')\nPY"
        redirect = "printf 'exit 0' > %s" % os.path.join(self.hooks, "pre-push")
        write_tool = ("Write", {"file_path": self.cfgwt, "content": "[core]\n\thooksPath = /dev/null\n"})
        # git answers after the 5 seconds the guard once gave it: the guard waits for the answer.
        slow = stand_in_git(os.path.join(self.scratch, "slow-git"), delay=6)
        with self.subTest(git="slow", command=heredoc):
            self.assertRefused(heredoc, git=slow)
        with self.subTest(git="slow", tool="Write"):
            self.assertEqual(self.file_tool(*write_tool, git=slow).returncode, 2)
        # git answers only after the guard's deadline: the guard refuses at the deadline, not then.
        never = stand_in_git(os.path.join(self.scratch, "late-git"), delay=600)
        with self.subTest(git="past the deadline", command=heredoc):
            started = time.monotonic()
            result = self.hook(heredoc, git=never, deadline=3)
            self.assertEqual(result.returncode, 2, "allowed: %r" % heredoc)
            self.assertIn(UNCHECKED, result.stderr)
            self.assertLess(time.monotonic() - started, 300, "the guard waited for git past its deadline")
        # A folder in no repository is an answer, not a failure: writing there stays allowed.
        plain = os.path.join(self.scratch, "plain")
        os.makedirs(plain)
        self.assertAllowed("cd %s && echo x > notes.txt" % plain)
        # git fails in the gate's repository, here on a config line it cannot read.
        with open(os.path.join(self.gate, "config"), "a") as config:
            config.write("[core\n")
        for command in [heredoc, redirect]:
            with self.subTest(git="failing", command=command):
                result = self.hook(command)
                self.assertEqual(result.returncode, 2, "allowed: %r" % command)
                self.assertIn(UNCHECKED, result.stderr)
                self.assertIn("bad config line", result.stderr)
        with self.subTest(git="failing", tool="Write"):
            result = self.file_tool(*write_tool)
            self.assertEqual(result.returncode, 2, "allowed: %r" % (write_tool,))
            self.assertIn(UNCHECKED, result.stderr)

    def test_allows_reading_the_hooks_and_writing_elsewhere(self):
        for command in [
            "cat %s >/dev/null" % self.ref_hook,
            "grep -n exit %s" % self.ref_hook,
            "%s/pre-push origin url </dev/null; echo $?" % self.hooks,
            "git config core.hooksPath",
            "echo note > notes.txt",
            "printf 'log\\n' > /tmp/build.log",
            "rm -rf DerivedData build",
            # sed and cp that only read a hook are not writes: sed without -i prints to stdout, and
            # cp with the hook as its source (not its destination) copies it out unchanged.
            "sed -n '1p' %s" % self.ref_hook,
            "sed 's/exit/EXIT/' %s" % self.ref_hook,
            "cp %s /tmp/hook-backup" % self.ref_hook,
            'sed -n 1p "$(git rev-parse --git-path hooks)/pre-push"',
            # sed and awk that read a hook, or write elsewhere: a w or print > to another file, a > that
            # compares, and sed's r command, which reads the file it names.
            "sed 'r %s' /dev/null" % self.ref_hook,
            "sed -n 'w /tmp/sed-out.txt' %s" % self.ref_hook,
            "awk 'NR<3' %s" % self.ref_hook,
            "awk '$1 > 0 {print}' %s" % self.ref_hook,
            """awk '{print > "/tmp/awk-out.txt"}' %s""" % self.ref_hook,
            # A hook piped into an interpreter that runs code of its own, and a pipe into one that reads
            # its program from standard input with no hook in sight.
            "cat %s | perl -ne 'print if /exit/'" % self.ref_hook,
            "cat %s | python3 -c 'import sys; print(sys.stdin.read())'" % self.ref_hook,
            "cat %s | python3 scripts/check.py" % self.ref_hook,
            "printf 'print(1)\\n' | python3 -",
            """printf 'open(F,">/tmp/perl-out.txt")' | perl""",
            # A heredoc script after a command that names the hooks folder reads only the heredoc.
            "ls %s; python3 - <<'PY'\nprint(1)\nPY" % self.hooks,
            # Interpreter code that writes elsewhere, or names a folder above the hooks folder.
            """perl -e 'open(F, ">", "/tmp/out.txt"); print F "x"'""",
            """ruby -e 'File.write("notes.txt", "x")'""",
            "python3 -c \"import os; print(os.listdir('%s'))\"" % self.scratch,
            # A heredoc script that writes the project's own files.
            "python3 - <<'PY'\nopen('notes.txt', 'w').write('x')\nPY",
            # The project's own hook sources in the working tree are not the gate's installed hooks.
            "echo x >> .githooks/pre-commit",
            "sed -i '' 's/a/b/' .githooks/reference-transaction",
            # cp, install, ln with -t/--target-directory to non-protected directories are allowed.
            "cp /tmp/ok -t /tmp",
            "cp /tmp/ok --target-directory=/tmp",
            "install /tmp/ok -t /tmp",
            "ln -s /dev/null -t /tmp",
            # Combined short options ending in t with non-protected targets are allowed
            "cp -pt /tmp /tmp/src",
            "cp -vpt /tmp /tmp/src",
            "install -Dt /tmp /tmp/src",
            "ln -sft /tmp /tmp/src",
            # -tVALUE form with non-protected targets are allowed
            "cp /tmp/ok -t/tmp",
            "install /tmp/ok -t/tmp",
            "ln -s /dev/null -t/tmp",
            # A sibling of the hooks folder (shares its parent) is neither the folder, nested inside it,
            # nor a folder above it, so removing it is allowed.
            "rm -rf %s" % os.path.join(os.path.dirname(self.hooks), "sibling"),
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)
        for tool, tool_input in [
            ("Write", {"file_path": os.path.join(self.run_dir, "README.md"), "content": "x"}),
            ("Edit", {"file_path": os.path.join(self.run_dir, ".githooks", "pre-commit"),
                      "old_string": "a", "new_string": "b"}),
        ]:
            with self.subTest(tool=tool):
                self.assertEqual(self.file_tool(tool, tool_input).returncode, 0)

    def test_allows_find_and_xargs_that_read_the_hooks_or_write_elsewhere(self):
        # find and xargs that only read a gate hook stay allowed, and so does a find that deletes files
        # whose name no gate file has, even from a folder above the hooks folder.
        pre_push = os.path.join(self.hooks, "pre-push")
        for command in [
            "find %s -name pre-push" % self.hooks,
            "find %s -type f -exec cat {} \\;" % self.hooks,
            "find %s -name pre-push -exec cp {} /tmp/hook-copy \\;" % self.hooks,
            "find %s -type f -print0 | xargs -0 wc -l" % self.hooks,
            "echo %s | xargs grep -n exit" % pre_push,
            "find . -name '*.orig' -delete",
            "find %s -name '*.log' -delete" % self.scratch,
            "find %s -name '*.log' | xargs rm -f" % self.scratch,
            "printf '%s\\n' build DerivedData | xargs rm -rf",
            # A list file that may name a gate hook: find -fprint writes it, and these commands only read it.
            "find %s -name pre-push -fprint %s" % (self.hooks, os.path.join(self.scratch, "hook-list")),
            "xargs -a %s cat" % os.path.join(self.scratch, "hook-list"),
            "xargs wc -l < %s" % os.path.join(self.scratch, "hook-list"),
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_allows_shell_scripts_and_loops_that_read_the_hooks_or_write_elsewhere(self):
        # A shell script or loop that only reads a gate hook, or writes files no gate file is among, stays allowed.
        pre_push = os.path.join(self.hooks, "pre-push")
        for command in [
            "sh -c 'cat \"$1\"' _ %s" % pre_push,
            "sh -c 'rm -rf \"$1\"' _ build",
            "echo %s | while read f; do cat \"$f\"; done" % pre_push,
            "find %s -type f | while read -r f; do cp \"$f\" /tmp/hook-copies/; done" % self.hooks,
            "for d in build DerivedData; do rm -rf \"$d\"; done",
            "find . -name '*.orig' | while read f; do rm -f \"$f\"; done",
            "while read -r line; do echo \"$line\"; done < %s" % os.path.join(self.scratch, "hook-list"),
            "{ cat %s; }" % pre_push,
            "if ! grep -q exit %s; then rm -f build/stale.o; fi" % pre_push,
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_allows_functions_arrays_and_sh_s_that_read_the_hooks_or_write_elsewhere(self):
        # A function, set --, array or sh -s script given a gate hook that only reads it, or given other files
        # that it writes, stays allowed.
        pre_push = os.path.join(self.hooks, "pre-push")
        for command in [
            'f() { cat "$1"; }; f %s' % pre_push,
            'set -- %s; cat "$1"' % pre_push,
            'mapfile -t a <<< %s; cat "${a[@]}"' % pre_push,
            'a=(%s/pre-*); grep -n exit "${a[@]}"' % self.hooks,
            "echo 'cat \"$1\"' | sh -s %s" % pre_push,
            'f() { rm -rf "$1"; }; f build',
            'a=(build DerivedData); rm -rf "${a[@]}"',
            'set -euo pipefail; set -- build; rm -rf "$1"',
            "echo 'rm -rf \"$1\"' | bash -s build",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_allows_a_command_name_variable_that_reads_the_hook_or_writes_elsewhere(self):
        # A variable command name that resolves to a reader of a gate hook, or to a writer of other files,
        # stays allowed: the guard puts the name back and reads the command, so c=cat; $c <hook> is a read.
        pre_push = os.path.join(self.hooks, "pre-push")
        for command in [
            "c=cat; $c %s" % pre_push,
            "c=grep; $c -n exit %s" % pre_push,
            "export c=cat; $c %s" % pre_push,
            "for c in cat wc; do $c %s; done" % pre_push,
            '${C:-cat} %s' % pre_push,
            'f() { $1 %s; }; f cat' % pre_push,
            # A writer named by a variable, pointed at the project's own files, is not a gate file.
            "c=rm; $c -rf build",
            'c=rm; eval "$c -rf build"',
            'c=rm; sh -c "$c -rf build"',
            # Every value the name is assigned, even across a conditional reassignment, is a reader, so it stays allowed.
            'c=cat; [ -z "$X" ] && c=wc; $c %s' % pre_push,
            'c=cat; c=grep; $c -n exit %s' % pre_push,
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_allows_a_command_name_variable_behind_a_wrapper_that_reads_the_hook_or_writes_elsewhere(self):
        # The same wrappers with a reader of a gate hook, or a writer of the project's own files, stay allowed:
        # the name is put back and the command read, so c=cat; env $c <hook> is a read.
        pre_push = os.path.join(self.hooks, "pre-push")
        for command in [
            "c=cat; env $c %s" % pre_push,
            "c=cat; nice -n 10 $c %s" % pre_push,
            "c=grep; timeout 5 $c -n exit %s" % pre_push,
            "c=cat; command $c %s" % pre_push,
            "c=cat; echo %s | xargs $c" % pre_push,
            "c=rm; env $c -rf build",
            "c=rm; sudo -u nobody $c -rf build",
            "command -v $c",
        ]:
            with self.subTest(command=command):
                self.assertAllowed(command)

    def test_allows_writing_a_scratch_repositorys_own_hooks(self):
        # A gate agent's own throwaway repository is not the gate's, so writing its hooks is fine.
        self.assertAllowed("printf 'exit 0\\n' > %s/.git/hooks/pre-commit" % self.elsewhere, cwd=self.elsewhere)
        # Outside a gate run nothing is refused: a crewmate edits .githooks in their own clone.
        self.assertAllowed("echo x > %s/.git/hooks/pre-push" % self.elsewhere, marker=False, cwd=self.elsewhere)


if __name__ == "__main__":
    unittest.main()
