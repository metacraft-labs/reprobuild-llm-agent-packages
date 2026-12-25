## No tracked file of this public repository points into a private one.
##
## WHY.  This repository is public; the repositories that hold its maintainers'
## plans, specifications and issue records are not.  A comment that explains
## code by citing one of those ("see <repo> issue <date>-<title>", a spec path,
## a milestone plan) sends a public reader somewhere they cannot go, and the
## pointer itself publishes internal planning detail.  The reason belongs in
## the comment, in words a reader of this repository can check.
##
## WHAT THIS CHECKS.  `git grep` over every tracked file (binary files
## included, case-insensitive) for the SHAPES such pointers take, so that the
## check itself names no private repository:
##   * a repository name ending in `-pm` or `-specs`;
##   * a `.milestones` plan file with the `.org` extension;
##   * an `issues/<yyyy>-<mm>-<dd>-...` record path, or a bare
##     `<yyyy>-<mm>-<dd>-<four or more words>` record name;
##   * a path to a Markdown file under `spec/`, or a bare
##     `<Hyphenated-Topic>.md §<section>` citation;
##   * any `<Hyphenated-Topic>.md` at the end of a line, because the section of
##     a wrapped citation stands on the next line;
##   * a milestone deliverable label (`M<n> deliverable`).
## The tree must have none.  The shapes are chosen to miss this repository's
## own and its upstreams' documents (a single-word `AGENTS.md §` citation, a
## public `README.md` link); a public name that does take one of these shapes
## would have to be reworded too.
##
## CONTROL.  Each pattern, run the same way on its own over a synthetic file
## that holds one example of each shape, must match exactly its own example.  The
## examples are assembled at run time, so this file itself has none of the
## shapes and passes its own check.  A second control finds a known line in
## tracked `repro.nim`, so an empty result means "searched, none found" and
## not "no tracked file was searched".
##
## NO MOCKS: the real `git`, the real checkout.

import std/[os, osproc, streams, strtabs, strutils, tempfiles, unittest]

const
  Patterns = [
    r"[a-z][a-z0-9_-]*-(pm|specs)\b",
    r"\.milestones\.org\b",
    r"issues/20[0-9]{2}-[0-9]{2}-[0-9]{2}-",
    r"\bspec/[A-Za-z0-9_./-]+\.md",
    r"[0-9]{4}-[0-9]{2}-[0-9]{2}-[a-z0-9]+(-[a-z0-9]+){3,}",
    r"[A-Za-z]+(-[A-Za-z]+)+\.md[`]* *§",
    r"[A-Za-z]+(-[A-Za-z]+)+\.md[`]*$",
    r"\bM[0-9]+ deliverable",
  ]
  ## One synthetic line per shape, in the order of ``Patterns``; each is
  ## joined from pieces, so the shape exists only at run time.
  Dash = "-"
  Dot = "."
  Day = "2026" & Dash & "01" & Dash & "02"
  ControlLines = [
    "see the example" & Dash & "pm repository",
    "the Example-Plan" & Dot & "milestones" & Dot & "org plan",
    "recorded in issues/" & Day & "-an-example-record.md file",
    "as spec/" & "Example-Topic" & Dot & "md says",
    "the " & Day & "-an-example-of-a-record record",
    "as Example-Topic" & Dot & "md " & "§ Section says",
    "the section named in Another-Example" & Dot & "md",
    "the M" & "7 deliverable",
  ]

static: doAssert Patterns.len == ControlLines.len, "one example per pattern"

proc repoRoot(): string =
  ## The checkout this test file is in: the directory holding ``repro.nim``.
  result = currentSourcePath().parentDir
  while not fileExists(result / "repro.nim"):
    let up = result.parentDir
    if up == result:
      raise newException(IOError, "no repro.nim above " & currentSourcePath())
    result = up

proc gitEnv(): StringTableRef =
  ## The caller's environment, with git's user and system configuration
  ## switched off and every inherited `GIT_*` variable dropped (a hook sets
  ## `GIT_DIR` and `GIT_INDEX_FILE`), so that no local setting changes what is
  ## searched.
  result = newStringTable(modeCaseSensitive)
  for key, value in envPairs():
    if not key.startsWith("GIT_"):
      result[key] = value
  result["GIT_CONFIG_GLOBAL"] = "/dev/null"
  result["GIT_CONFIG_NOSYSTEM"] = "1"
  result["GIT_TERMINAL_PROMPT"] = "0"

proc grepHitsWith(dir: string; extra, patterns: openArray[string]): tuple[
    code: int, lines: seq[string]] =
  ## ``git grep`` for ``patterns`` in ``dir``; exit 1 means no match.
  var args = @["grep", "-n", "-a", "-i", "-E"]
  args.add(extra)
  for p in patterns:
    args.add("-e")
    args.add(p)
  let p = startProcess("git", workingDir = dir, args = args, env = gitEnv(),
    options = {poUsePath, poStdErrToStdOut})
  defer: p.close()
  let output = p.outputStream.readAll()
  result.code = p.waitForExit()
  for line in output.splitLines():
    if line.len > 0:
      result.lines.add(line)

proc grepHits(dir: string; extra: openArray[string]): tuple[code: int,
    lines: seq[string]] =
  ## ``git grep`` for ``Patterns`` in ``dir``; exit 1 means no match.
  grepHitsWith(dir, extra, Patterns)

suite "no pointer into a private repository":
  test "control: every shape is matched in a synthetic file":
    let dir = createTempDir("no-private-references-", "")
    try:
      writeFile(dir / "control.txt", ControlLines.join("\n") & "\n")
      let hits = grepHits(dir, ["--no-index"])
      checkpoint($hits)
      check hits.code == 0
      check hits.lines.len == ControlLines.len
      # Each pattern on its own matches exactly its own example line.
      for i, pattern in Patterns:
        let one = grepHitsWith(dir, ["--no-index"], [pattern])
        checkpoint(pattern & " -> " & $one)
        check one.code == 0
        check one.lines.len == 1 and one.lines[0].endsWith(ControlLines[i])
    finally:
      removeDir(dir)

  test "control: tracked files are searched":
    let hits = grepHitsWith(repoRoot(), [], ["^## Reprobuild LLM agent packages"])
    checkpoint($hits)
    check hits.code == 0
    check hits.lines.len == 1 and hits.lines[0].startsWith("repro.nim:1:")

  test "no tracked file matches":
    let hits = grepHits(repoRoot(), [])
    checkpoint("matches:\n" & hits.lines.join("\n"))
    check hits.code == 1
    check hits.lines.len == 0
