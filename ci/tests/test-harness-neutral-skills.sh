#!/bin/bash
#
# The skills, their reference files, the procedures and the always-loaded rules
# name no harness's tools and assume no harness's behaviour. They say what must
# happen -- enter a worktree, run in the background, start a fresh context --
# and docs/nicegram/harness/ says how each harness does it. A tool name written
# back into a skill reads as ordinary prose in review and makes the skill
# silently wrong in every other harness, which is the failure this file exists
# for. It also asserts that the layer is wired: a capability with no mapping
# for a harness, or a configuration entry whose file is missing, is ignored
# without a word by an agent and by a harness alike.
#
# With paths as arguments it scans only those for the names, which is how a
# translation checks its own file. Without, it scans the standard set and
# asserts the wiring. ci/tests/run-all.sh picks it up by its test-*.sh name;
# learn-from-feedback and edit-figma-design run the suite after a change to
# instruction text.
#
# Allowed by design: `claude/...` branch names (branches that exist, not a
# harness), CLAUDE.md, .claude/ and .opencode/ as repository paths, an
# integration's tool names (the Figma and Firebase MCP servers), and "the app"
# meaning Nicegram. notify_phone is the mobile notifications plugin's tool and
# is in the pattern on purpose: a skill does not notify the human by hand. What
# the harness does by itself is what the human gets. It is not an integration's
# tool name, which the list above allows.
# docs/nicegram/harness/ is not scanned: naming harnesses is what it is for.
# This file lives outside the scanned set, so its own patterns do not trip it.

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"

failures=0
check() { # $1=label  $2=expected  $3=actual
  if [ "$2" = "$3" ]; then
    echo "  ok   $1"
  else
    echo "  FAIL $1"
    echo "         expected: [$2]"
    echo "         actual:   [$3]"
    failures=$((failures + 1))
  fi
}

PATTERN='EnterWorktree|ExitWorktree|change_directory|run_in_background|ToolSearch|mcp__ccd_|start_session|use_worktree|own_initiative|user_asked|`initiation:|context: "fresh"|#<session id>|general-purpose|Explore or Plan|superpowers:[a-z]|(^|[^a-zA-Z0-9_./-])/(diagnose-crash|fix-crash|triage-crashes)([^a-zA-Z0-9_-]|$)|scratchpad|Bash (tool|call)|[Gg]it clamp|[Tt]he clamp([^a-zA-Z]|$)|[Cc]lamp refuses|[Cc]lamp-legal|[Cc]lamps git|[Cc]lamped to (itself|this worktree)|Claude (Code|Desktop)|claude_desktop_config|\.claude/settings|claude plugin|proposal card|triage card|terminal session|session.s folders?|the app made|[Tt]he app shows at most|`paths:`|`Monitor`|file viewer|copy button|Run button|child session|parent session|outlives its call|carry into (later|every)|10-minute|prompt hook|description, the hook|marketplace plugin|a card they|the cards of step|child of a child|child of this session|sticks \(step 2\)|harness then forbids|this harness (has|does)|path-scoped|subagent_depth|background-result|sessionID|opencode_session_|(^|[^a-zA-Z0-9_/])tools\.[a-z_]+(\.|[^a-zA-Z0-9_]|$)|session\.(move|rename|interrupt)|worktree_(create|remove|list)|"(general|explore)"|`(general|explore)`|agents\.general|<subagent>|kind="(subagent|shell)"|state="(running|completed)"|OpenCode|opencode\.jsonc|Code Mode|`execute`|notify_phone|opencode-mobile-notifications|Always Notify'

if [ "$#" -eq 0 ]; then
  set -- "$ROOT"/.agents/skills/*/SKILL.md \
          "$ROOT"/.agents/skills/*/reference/*.md \
          "$ROOT"/.agents/skills/*/tests/*.md \
          "$ROOT"/docs/nicegram/procedures/*.md \
          "$ROOT"/docs/nicegram/reference/*.md \
          "$ROOT"/docs/nicegram/conventions/*.md \
          "$ROOT"/NICEGRAM-AGENTS.md
  wiring=1
else
  wiring=0
fi

# A path that names nothing scans nothing and would pass: refuse it, so that a
# translation's check of its own file cannot go green on a typo.
missing=""
for p in "$@"; do
  [ -f "$p" ] || missing="$missing $p"
done
if [ -n "$missing" ]; then
  echo "test-harness-neutral-skills: FAIL -- no such file to scan:$missing" | sed "s|$ROOT/||g"
  exit 1
fi

# grep exits 1 on no match, which is the passing case, hence `|| true`.
offending="$(grep -nE "$PATTERN" "$@" 2>/dev/null || true)"

if [ -n "$offending" ]; then
  echo "test-harness-neutral-skills: FAIL -- a harness's tool, naming, behaviour, product or configuration is named in:"
  printf '%s\n' "$offending" | sed "s|$ROOT/||"
  echo ""
  echo "Say what must happen and why, name the capability, and let"
  echo "docs/nicegram/harness/ say how each harness does it."
  failures=$((failures + 1))
else
  echo "test-harness-neutral-skills: ok -- no harness is named or assumed in $# scanned file(s)"
fi

if [ "$wiring" = 1 ]; then
  H="$ROOT/docs/nicegram/harness"

  for f in README.md claude-code.md opencode.md; do
    check "docs/nicegram/harness/$f exists" "file" "$([ -f "$H/$f" ] && echo file || echo missing)"
  done

  if [ -f "$H/README.md" ]; then
    caps="$(awk '/^## /{ on = ($0 == "## The capabilities") } on && /^### /{ sub(/^### /, ""); print }' "$H/README.md")"
    n="$(printf '%s\n' "$caps" | grep -c .)"
    check "README.md defines capabilities under '## The capabilities'" "yes" "$([ "$n" -gt 0 ] && echo yes || echo no)"
    for hf in "$H"/*.md; do
      [ "$(basename "$hf")" = README.md ] && continue
      lacking=""
      while IFS= read -r c; do
        [ -n "$c" ] || continue
        grep -qxF "### $c" "$hf" || lacking="$lacking, $c"
      done <<< "$caps"
      check "$(basename "$hf") maps every capability" "" "$lacking"
    done
  fi

  check ".opencode/opencode.jsonc loads docs/nicegram/harness/opencode.md" "yes" \
    "$(grep -q '"docs/nicegram/harness/opencode.md"' "$ROOT/.opencode/opencode.jsonc" 2>/dev/null && echo yes || echo no)"
  check "CLAUDE.md imports docs/nicegram/harness/claude-code.md" "yes" \
    "$(grep -qxF '@docs/nicegram/harness/claude-code.md' "$ROOT/CLAUDE.md" 2>/dev/null && echo yes || echo no)"

  # The suite nothing else calls would go unrun after an instruction change
  # without these two steps.
  for f in .agents/skills/learn-from-feedback/SKILL.md .agents/skills/edit-figma-design/SKILL.md; do
    check "$f runs ci/tests/run-all.sh after a change to instruction text" "yes" \
      "$(grep -q 'bash ci/tests/run-all.sh' "$ROOT/$f" 2>/dev/null && echo yes || echo no)"
  done
fi

if [ "$failures" -ne 0 ]; then
  echo ""
  echo "test-harness-neutral-skills: $failures check(s) failed"
  exit 1
fi
echo "test-harness-neutral-skills: all passed"
