#!/bin/bash
#
# Skills and their helper scripts must not call Atlassian MCP tools. The
# recurring flows -- PRs, pipelines, Jira reads, searches and transitions --
# go through .agents/scripts/bb-api.sh over the REST APIs with ~/.netrc auth;
# the Atlassian MCP servers stay connected only for ad-hoc questions in a
# chat, which no file under .agents/ encodes. An MCP call written back into a
# skill reads as ordinary prose in review and silently reintroduces exactly
# what the scripts replaced: dependence on a changing connector tool surface
# (and on its deprecated v1 endpoint, which is why the migration happened).
#
# The pattern list is the union of the tool names the migration replaced and
# the names of other Atlassian-connector tools covering the same operations.
# A bare "MCP" or "Atlassian MCP" mention is allowed: prose may still say the
# connector exists for ad-hoc use. This file lives outside the scanned dirs,
# so its own patterns do not trip it; the .agents/scripts/tests suite holds
# the behaviour tests for bb-api.sh itself.
#
# ci/tests/run-all.sh picks this up by its test-*.sh name.

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCAN_ROOT="$HERE/../../.agents"

PATTERN='mcp__atlassian|bitbucketPullRequest|bitbucketPipeline|bitbucketRepoContent|bitbucketWorkspace|bitbucketRepository|bitbucketDeployment|bitbucketEnvironment|getJiraIssueRemoteIssueLinks|getJiraIssue|searchJiraIssuesUsingJql|searchConfluence|getConfluenceContent|getAccessibleAtlassianResources|getTransitionsForJiraIssue|transitionJiraIssue|addOrEditJiraIssueComment|listJiraIssueComments|createIssueLink|createJiraIssue|editJiraIssue|atlassianUserInfo|getContentFormatGuide'

[ -d "$SCAN_ROOT/skills" ] || { echo "test-atlassian-mcp-names: FAIL -- no .agents/skills to scan"; exit 1; }
[ -d "$SCAN_ROOT/scripts" ] || { echo "test-atlassian-mcp-names: FAIL -- no .agents/scripts to scan"; exit 1; }

# grep exits 1 on no match, which is the passing case, hence `|| true`.
offending="$(grep -rnE "$PATTERN" "$SCAN_ROOT/skills" "$SCAN_ROOT/scripts" 2>/dev/null || true)"

if [ -n "$offending" ]; then
  echo "test-atlassian-mcp-names: FAIL -- Atlassian MCP tool names in .agents/skills or .agents/scripts:"
  printf '%s\n' "$offending"
  echo ""
  echo "Replace the call with .agents/scripts/bb-api.sh (see its usage); keep the"
  echo "await-review state machine, run-verdict.sh, the autonomy contract and halt"
  echo "conditions otherwise untouched."
  exit 1
fi
echo "test-atlassian-mcp-names: all passed"
