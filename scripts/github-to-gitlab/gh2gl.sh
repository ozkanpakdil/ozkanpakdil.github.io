#!/usr/bin/env bash
#
# gh2gl.sh — mirror GitHub repositories into GitLab, keeping them in sync.
#
# For every repository of a GitHub owner it:
#   1. compares the GitHub refs against the GitLab refs (branch + tag SHAs),
#   2. does nothing when they are identical,
#   3. otherwise force-pushes the GitHub state over the GitLab project.
#
# GitLab projects that do not exist yet are created through the GitLab API.
# A GITLAB_TOKEN is only required for that (and for setting visibility);
# pushing itself works over SSH without any token.
#
# Requires: git, curl, and either `gh` (authenticated) or GITHUB_TOKEN.
# Tested on macOS with bash 3.2, so no bash 4+ features are used.

set -uo pipefail

# --------------------------------------------------------------------------
# Configuration (every value can be overridden from the environment)
# --------------------------------------------------------------------------
GH_OWNER="${GH_OWNER:-ozkanpakdil}"                 # GitHub user or org
GL_HOST="${GL_HOST:-gitlab.com}"                     # GitLab instance
GL_NAMESPACE="${GL_NAMESPACE:-ozkanpakdil}"         # GitLab user or group
GITLAB_TOKEN="${GITLAB_TOKEN:-${GL_TOKEN:-}}"        # PAT with `api` + `write_repository`
GITHUB_TOKEN="${GITHUB_TOKEN:-${GH_TOKEN:-}}"        # PAT with `repo` (only if `gh` is absent)
CACHE_DIR="${CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/gh2gl}"
JOBS="${JOBS:-6}"                                   # parallel repositories
PRIVATE_AS="${PRIVATE_AS:-mirror}"                  # mirror | public | private | skip
INCLUDE_FORKS="${INCLUDE_FORKS:-1}"
INCLUDE_ARCHIVED="${INCLUDE_ARCHIVED:-1}"
CREATE_MISSING="${CREATE_MISSING:-1}"               # create absent GitLab projects
PRUNE_BRANCHES="${PRUNE_BRANCHES:-1}"               # delete GitLab branches gone from GitHub
PRUNE_TAGS="${PRUNE_TAGS:-0}"                       # delete GitLab tags gone from GitHub
SET_VISIBILITY="${SET_VISIBILITY:-1}"               # align GitLab visibility with GitHub
DRY_RUN="${DRY_RUN:-0}"
VISIBILITY_ONLY="${VISIBILITY_ONLY:-0}"   # only align visibility/default branch
FORCE="${FORCE:-0}"                                 # push even when in sync
CHECK_ONLY="${CHECK_ONLY:-0}"                       # exit 3 when something differs
VERBOSE="${VERBOSE:-0}"
ONLY=""; SKIP=""; REPORT_FILE=""

# --------------------------------------------------------------------------
# Output helpers
# --------------------------------------------------------------------------
if [ -t 1 ]; then
  C_RST=$'\033[0m'; C_DIM=$'\033[2m'; C_RED=$'\033[31m'; C_GRN=$'\033[32m'
  C_YEL=$'\033[33m'; C_BLU=$'\033[36m'; C_BLD=$'\033[1m'
else
  C_RST=""; C_DIM=""; C_RED=""; C_GRN=""; C_YEL=""; C_BLU=""; C_BLD=""
fi

ts() { date +%H:%M:%S; }
log()  { printf '%s[%s]%s %s\n' "$C_DIM" "$(ts)" "$C_RST" "$*"; }
info() { printf '%s  ->%s %s\n' "$C_BLU" "$C_RST" "$*"; }
ok()   { printf '%s  ok%s %s\n' "$C_GRN" "$C_RST" "$*"; }
warn() { printf '%swarn%s %s\n' "$C_YEL" "$C_RST" "$*" >&2; }
err()  { printf '%serr %s%s\n' "$C_RED" "$*" "$C_RST" >&2; }
dbg()  { [ "$VERBOSE" -eq 1 ] && printf '%sdbg  %s%s\n' "$C_DIM" "$*" "$C_RST"; return 0; }

usage() {
  cat <<'EOF'
gh2gl.sh — mirror GitHub repositories into GitLab, syncing only what changed.

USAGE
  gh2gl.sh [options]

OPTIONS
  --owner USER            GitHub owner              (default: ozkanpakdil)
  --namespace NS          GitLab namespace          (default: ozkanpakdil)
  --host HOST             GitLab host               (default: gitlab.com)
  --jobs N                Parallel repositories     (default: 6)
  --only PATTERN          Only repos matching PATTERN (repeatable, glob)
  --skip PATTERN          Skip repos matching PATTERN (repeatable, glob)
  --private-as MODE       private GitHub repos ->  mirror | public | private | skip
  --no-create             Do not create missing GitLab projects
  --no-prune              Keep GitLab branches that no longer exist on GitHub
  --prune-tags            Also delete GitLab tags that no longer exist on GitHub
  --no-set-visibility     Do not change the visibility of existing GitLab projects
  --no-forks              Skip GitHub forks
  --no-archived           Skip archived GitHub repositories
  --force                 Push every repository, even when it is already in sync
  --visibility-only      Do not push anything, only align visibility and default branch
  --dry-run               Only report what would happen, change nothing
  --check                 Like --dry-run, but exit 3 when differences are found
  --report FILE           Write a TSV report of every repository
  --verbose               Print debug output
  -h, --help              Show this help

ENVIRONMENT
  GH_OWNER, GL_HOST, GL_NAMESPACE, GITLAB_TOKEN, GITHUB_TOKEN,
  CACHE_DIR, JOBS, PRIVATE_AS

NOTES
  * Pushing uses SSH (git@host:namespace/repo.git) when an SSH key is set up.
    GITLAB_TOKEN is only needed to create projects and to set visibility.
  * Repositories are force-pushed; GitLab wins nothing, GitHub is the source
    of truth.
  * A repository with no commits on GitHub is skipped.

EXIT CODES
  0 success   1 errors occurred   2 bad usage   3 differences found (--check)
EOF
}

# --------------------------------------------------------------------------
# Argument parsing
# --------------------------------------------------------------------------
while [ $# -gt 0 ]; do
  case "$1" in
    --owner)        GH_OWNER="$2"; shift 2 ;;
    --namespace)    GL_NAMESPACE="$2"; shift 2 ;;
    --host)         GL_HOST="$2"; shift 2 ;;
    --jobs)         JOBS="$2"; shift 2 ;;
    --only)         ONLY="$ONLY $2"; shift 2 ;;
    --skip)         SKIP="$SKIP $2"; shift 2 ;;
    --private-as)   PRIVATE_AS="$2"; shift 2 ;;
    --no-create)    CREATE_MISSING=0; shift ;;
    --no-prune)     PRUNE_BRANCHES=0; shift ;;
    --prune-tags)   PRUNE_TAGS=1; shift ;;
    --no-set-visibility) SET_VISIBILITY=0; shift ;;
    --no-forks)     INCLUDE_FORKS=0; shift ;;
    --no-archived)  INCLUDE_ARCHIVED=0; shift ;;
    --force)        FORCE=1; shift ;;
    --visibility-only) VISIBILITY_ONLY=1; shift ;;
    --dry-run)      DRY_RUN=1; shift ;;
    --check)        DRY_RUN=1; CHECK_ONLY=1; shift ;;
    --report)       REPORT_FILE="$2"; shift 2 ;;
    --verbose|-v)   VERBOSE=1; shift ;;
    -h|--help)      usage; exit 0 ;;
    *)              err "unknown option: $1"; usage; exit 2 ;;
  esac
done

case "$PRIVATE_AS" in mirror|public|private|skip) ;; *) err "--private-as must be mirror|public|private|skip"; exit 2 ;; esac

command -v git  >/dev/null 2>&1 || { err "git is required"; exit 2; }
command -v curl >/dev/null 2>&1 || { err "curl is required"; exit 2; }

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/gh2gl.XXXXXX")"
cleanup() { rm -rf "$WORKDIR"; }
trap cleanup EXIT INT TERM
mkdir -p "$WORKDIR/results"
if ! mkdir -p "$CACHE_DIR" 2>/dev/null; then
  warn "cannot use cache dir $CACHE_DIR, falling back to a temporary one"
  CACHE_DIR="$WORKDIR/cache"
  mkdir -p "$CACHE_DIR"
fi

# --------------------------------------------------------------------------
# JSON helper (jq when available, python3 as fallback)
# --------------------------------------------------------------------------
JSON_TOOL=""
if command -v jq >/dev/null 2>&1; then
  JSON_TOOL=jq
elif command -v python3 >/dev/null 2>&1; then
  JSON_TOOL=python3
fi

json_field() { # json_field <file> <jq-ish path>  -> value or empty
  local file="$1" path="$2"
  [ -s "$file" ] || return 0
  case "$JSON_TOOL" in
    jq)      jq -r "$path // empty" "$file" 2>/dev/null ;;
    python3) python3 - "$file" "$path" <<'PY' 2>/dev/null
import json,sys
try:
    data=json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
path=sys.argv[2]
for part in path.strip('."').replace('[0]','.[0]').split('.'):
    if part=='' or part=='[]': continue
    if isinstance(data,list):
        try: data=data[int(part)]
        except Exception: sys.exit(0)
    elif isinstance(data,dict):
        if part not in data: sys.exit(0)
        data=data[part]
    else: sys.exit(0)
print(data if not isinstance(data,(dict,list)) else json.dumps(data))
PY
    ;;
  esac
}

json_str() { # json_str <string> -> quoted JSON string
  local s="$1"
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$s" 2>/dev/null && return 0
  fi
  printf '"%s"' "$(printf '%s' "$s" | sed 's/\\/\\\\/g; s/"/\\"/g')"
}

# --------------------------------------------------------------------------
# GitLab API
# --------------------------------------------------------------------------
GL_HDR="$WORKDIR/gl_header"
API_BODY="$WORKDIR/api_body"
if [ -n "$GITLAB_TOKEN" ]; then
  # Token is passed via a header file so it never shows up in the process list.
  printf 'PRIVATE-TOKEN: %s\n' "$GITLAB_TOKEN" > "$GL_HDR"
  chmod 600 "$GL_HDR"
fi

API_DISABLED=0

gl_api() { # gl_api <METHOD> <path> [json-body] -> prints HTTP status, body in $API_BODY
  local method="$1" path="$2" body="${3:-}" code
  local args=(-sS -o "$API_BODY" -w '%{http_code}' -X "$method" --max-time 60)
  [ -n "$GITLAB_TOKEN" ] && args+=(-H "@$GL_HDR")
  if [ -n "$body" ]; then
    args+=(-H 'Content-Type: application/json' --data "$body")
  fi
  code="$(curl "${args[@]}" "https://$GL_HOST/api/v4$path" 2>/dev/null)"
  code="${code:-000}"
  # The anonymous API is rate limited; back off once, then stop using it.
  if [ "$code" = "429" ]; then
    sleep 3
    code="$(curl "${args[@]}" "https://$GL_HOST/api/v4$path" 2>/dev/null)"
    code="${code:-000}"
    if [ "$code" = "429" ]; then
      API_DISABLED=1
      warn "GitLab API rate limit reached, continuing without API calls"
    fi
  fi
  echo "$code"
}

urlenc() { # urlenc <path-like string> -> percent encoded
  local s="$1" out="" i c
  for (( i=0; i<${#s}; i++ )); do
    c="${s:$i:1}"
    case "$c" in
      [a-zA-Z0-9.~_-]) out="$out$c" ;;
      *) out="$out$(printf '%%%02X' "'$c")" ;;
    esac
  done
  printf '%s' "$out"
}

gl_namespace_id() { # numeric id of the target namespace
  local code
  code="$(gl_api GET "/users?username=$(urlenc "$GL_NAMESPACE")")"
  if [ "$code" = "200" ]; then
    json_field "$API_BODY" '.[0].id'
    return 0
  fi
  code="$(gl_api GET "/groups/$(urlenc "$GL_NAMESPACE")")"
  if [ "$code" = "200" ]; then
    json_field "$API_BODY" '.id'
    return 0
  fi
  return 1
}

# --------------------------------------------------------------------------
# Transport detection (SSH preferred, HTTPS + token as fallback)
# --------------------------------------------------------------------------
GH_TRANSPORT=""; GL_TRANSPORT=""
ASKPASS="$WORKDIR/askpass.sh"

detect_ssh() { # detect_ssh <host> -> 0 when the key is accepted
  # The output is captured first: `ssh -T` always exits non-zero, and with
  # `pipefail` that would mask the grep result.
  local out
  out="$(ssh -o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -T "git@$1" 2>&1)"
  printf '%s' "$out" | grep -qiE 'successfully authenticated|Welcome to (GitLab|GitHub)'
}

probe_transports() {
  if detect_ssh github.com; then
    GH_TRANSPORT="ssh"
  elif [ -n "$GITHUB_TOKEN" ]; then
    GH_TRANSPORT="https"
    cat > "$WORKDIR/gh_askpass.sh" <<'EOF'
#!/bin/sh
case "$1" in
  *[Uu]sername*) printf '%s\n' "x-access-token" ;;
  *[Pp]assword*) printf '%s\n' "$GH_TOKEN_ENV" ;;
  *) printf '%s\n' "" ;;
esac
EOF
    chmod 700 "$WORKDIR/gh_askpass.sh"
  else
    err "no GitHub access: SSH key missing and GITHUB_TOKEN unset"
    exit 2
  fi

  if detect_ssh "$GL_HOST"; then
    GL_TRANSPORT="ssh"
  elif [ -n "$GITLAB_TOKEN" ]; then
    GL_TRANSPORT="https"
    cat > "$ASKPASS" <<'EOF'
#!/bin/sh
case "$1" in
  *[Uu]sername*) printf '%s\n' "oauth2" ;;
  *[Pp]assword*) printf '%s\n' "$GL_ASKPASS_TOKEN" ;;
  *) printf '%s\n' "" ;;
esac
EOF
    chmod 700 "$ASKPASS"
    export GIT_ASKPASS="$ASKPASS" GIT_TERMINAL_PROMPT=0
  else
    err "no GitLab access: SSH key missing and GITLAB_TOKEN unset"
    exit 2
  fi
  log "transport: github=$GH_TRANSPORT gitlab=$GL_TRANSPORT"
}

gh_url()  { # gh_url <repo>
  if [ "$GH_TRANSPORT" = "ssh" ]; then
    printf 'git@github.com:%s/%s.git' "$GH_OWNER" "$1"
  else
    printf 'https://github.com/%s/%s.git' "$GH_OWNER" "$1"
  fi
}

gl_url()  { # gl_url <repo>
  if [ "$GL_TRANSPORT" = "ssh" ]; then
    printf 'git@%s:%s/%s.git' "$GL_HOST" "$GL_NAMESPACE" "$1"
  else
    printf 'https://%s/%s/%s.git' "$GL_HOST" "$GL_NAMESPACE" "$1"
  fi
}

gh_ls_remote() { # gh_ls_remote <repo> -> "sha<TAB>ref" lines for heads and tags
  local repo="$1" url
  url="$(gh_url "$repo")"
  if [ "$GH_TRANSPORT" = "https" ]; then
    # The token is passed through the environment, never as an argument.
    GH_TOKEN_ENV="$GITHUB_TOKEN" GIT_TERMINAL_PROMPT=0 \
    GIT_ASKPASS="$WORKDIR/gh_askpass.sh" git ls-remote --heads --tags "$url" 2>/dev/null
  else
    git ls-remote --heads --tags "$url" 2>/dev/null
  fi
}

gl_ls_remote() { # gl_ls_remote <repo>
  local repo="$1" url
  url="$(gl_url "$repo")"
  if [ "$GL_TRANSPORT" = "https" ]; then
    GL_ASKPASS_TOKEN="$GITLAB_TOKEN" GIT_TERMINAL_PROMPT=0 git ls-remote --heads --tags "$url" 2>/dev/null
  else
    git ls-remote --heads --tags "$url" 2>/dev/null
  fi
}

gl_ls_remote_symref() { # gl_ls_remote_symref <repo> -> name of the GitLab default branch
  local repo="$1" url
  url="$(gl_url "$repo")"
  if [ "$GL_TRANSPORT" = "https" ]; then
    GL_ASKPASS_TOKEN="$GITLAB_TOKEN" GIT_TERMINAL_PROMPT=0 git ls-remote --symref "$url" HEAD 2>/dev/null
  else
    git ls-remote --symref "$url" HEAD 2>/dev/null
  fi | awk '/^ref:/ {sub("refs/heads/", "", $2); print $2; exit}'
}

# --------------------------------------------------------------------------
# GitHub repository listing
# --------------------------------------------------------------------------
gh_repos_tsv() { # gh_repos_tsv <json file> <owner> -> TSV rows for one owner
  if command -v jq >/dev/null 2>&1; then
    jq -r --arg o "$2" '.[] | select(.owner.login == $o) | [(.name // ""), (.visibility // "public"), (.default_branch // ""), (if .fork then 1 else 0 end), (if .archived then 1 else 0 end)] | @tsv' "$1" 2>/dev/null
  else
    python3 - "$1" "$2" <<'PY' 2>/dev/null
import json,sys
owner=sys.argv[2]
for r in json.load(open(sys.argv[1])):
    if (r.get("owner") or {}).get("login") != owner: continue
    print("\t".join([r.get("name",""), r.get("visibility","public"),
                     r.get("default_branch") or "", "1" if r.get("fork") else "0",
                     "1" if r.get("archived") else "0"]))
PY
  fi
}

list_github_repos() {
  local page=1 code n
  if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    # GraphQL is owner-scoped and includes private repositories.
    gh repo list "$GH_OWNER" --limit 1000 \
      --json name,visibility,isFork,isArchived,defaultBranchRef \
      --jq '.[] | [(.name // ""), (.visibility // "public"), (.defaultBranchRef.name // ""), (if .isFork then 1 else 0 end), (if .isArchived then 1 else 0 end)] | @tsv' 2>/dev/null
    return $?
  fi
  if [ -n "$GITHUB_TOKEN" ]; then
    # /user/repos?affiliation=owner lists the repos the token owns (private
    # included); /users/:name/repos hides them, so it is not used here.
    while :; do
      code="$(curl -sS -o "$WORKDIR/gh_repos.json" -w '%{http_code}' --max-time 60 \
        -H "Authorization: Bearer $GITHUB_TOKEN" \
        "https://api.github.com/user/repos?affiliation=owner&per_page=100&page=$page")"
      [ "$code" = "200" ] || { err "GitHub API returned $code"; return 1; }
      gh_repos_tsv "$WORKDIR/gh_repos.json" "$GH_OWNER"
      n="$(json_field "$WORKDIR/gh_repos.json" 'length')"
      [ -z "$n" ] && n=0
      [ "$n" -lt 100 ] && break
      page=$((page + 1))
    done
    return 0
  fi
  err "no GitHub credentials: install/authenticate \`gh\` or set GITHUB_TOKEN"
  return 1
}

# --------------------------------------------------------------------------
# Filters
# --------------------------------------------------------------------------
matches_any() { # matches_any "<list>" <name>
  local list="$1" name="$2" pat
  for pat in $list; do
    # shellcheck disable=SC2053
    if [ "$name" = "$pat" ]; then return 0; fi
    case "$name" in
      $pat) return 0 ;;
    esac
  done
  return 1
}

# --------------------------------------------------------------------------
# Metadata helpers
# --------------------------------------------------------------------------
align_visibility() { # align_visibility <repo> <project id> <wanted> <current>
  local repo="$1" pid="$2" want="$3" have="$4"
  [ -n "$GITLAB_TOKEN" ] || return 0
  [ -n "$pid" ] || return 0
  [ "$SET_VISIBILITY" -eq 1 ] || return 0
  [ -n "$want" ] || return 0
  [ "$have" != "$want" ] || return 0
  local code
  code="$(gl_api PUT "/projects/$pid" "{\"visibility\":\"$want\"}")"
  if [ "$code" = "200" ] || [ "$code" = "201" ]; then
    log "visibility $repo -> $want"
  else
    warn "could not change visibility of $repo (HTTP $code)"
  fi
}

# --------------------------------------------------------------------------
# Per-repository work
# --------------------------------------------------------------------------
# result file content: <status>|<detail>
# status: in-sync | updated | created | missing | skipped | error
process_repo() {
  local repo="$1" visibility="$2" default_branch="$3" is_fork="$4" is_archived="$5" idx="$6"
  local result="$WORKDIR/results/$idx.status"
  local res_file="$WORKDIR/results/$idx.detail"
  local gh_ls gl_ls gh_branches gl_branches gh_tags gl_tags
  local want_visibility=""

  # Every worker gets its own API body file so parallel workers never clash.
  API_BODY="$WORKDIR/api_body.$idx"

  # --private-as skip: private GitHub repositories are excluded entirely.
  if [ "$visibility" = "private" ] && [ "$PRIVATE_AS" = "skip" ]; then
    printf 'skipped|private repository excluded by --private-as skip\n' > "$result"
    printf 'private, excluded\n' > "$res_file"
    return 0
  fi

  case "$visibility" in
    private) case "$PRIVATE_AS" in
                public)  want_visibility="public" ;;
                *)       want_visibility="private" ;;
              esac ;;
    *)       want_visibility="public" ;;
  esac

  # ---- GitHub side -------------------------------------------------------
  gh_ls="$(gh_ls_remote "$repo")"
  if [ -z "$gh_ls" ]; then
    printf 'skipped|repository has no commits or is not reachable\n' > "$result"
    printf 'no commits on GitHub\n' > "$res_file"
    return 0
  fi
  gh_branches="$(printf '%s\n' "$gh_ls" | awk '$2 ~ /^refs\/heads\// {print $1" "$2}' | sort -k2)"
  gh_tags="$(printf '%s\n' "$gh_ls" | awk '$2 ~ /^refs\/tags\// && $2 !~ /\^\{\}$/ {print $1" "$2}' | sort -k2)"

  # ---- GitLab side -------------------------------------------------------
  gl_ls="$(gl_ls_remote "$repo")"
  gl_branches="$(printf '%s\n' "$gl_ls" | awk '$2 ~ /^refs\/heads\// {print $1" "$2}' | sort -k2)"
  gl_tags="$(printf '%s\n' "$gl_ls" | awk '$2 ~ /^refs\/tags\// && $2 !~ /\^\{\}$/ {print $1" "$2}' | sort -k2)"

  local project_exists=0 project_id="" gl_visibility="" gl_default_branch="" api_code=""
  local created_implicitly=0
  [ -n "$gl_branches" ] && project_exists=1
  # The API is only consulted for empty projects and for metadata alignment,
  # which keeps the anonymous rate limit out of reach.
  if [ "$API_DISABLED" -eq 0 ] && { [ -n "$GITLAB_TOKEN" ] || [ "$project_exists" -eq 0 ]; }; then
    api_code="$(gl_api GET "/projects/$(urlenc "$GL_NAMESPACE/$repo")")"
    if [ "$api_code" = "200" ]; then
      project_exists=1
      project_id="$(json_field "$API_BODY" '.id')"
      gl_visibility="$(json_field "$API_BODY" '.visibility')"
      gl_default_branch="$(json_field "$API_BODY" '.default_branch')"
    fi
  fi

  # ---- Decide ------------------------------------------------------------
  # GitHub refs that GitLab does not have (or has with a different SHA) must
  # be pushed. Extra GitLab branches are only a reason to push when pruning
  # is enabled, because they would then be deleted.
  local gh_refs gl_refs missing_refs extra_refs
  # `comm` compares whole lines, so both lists must use plain `sort` order.
  gh_refs="$(printf '%s\n%s\n' "$gh_branches" "$gh_tags" | grep -v '^$' | sort)"
  gl_refs="$(printf '%s\n%s\n' "$gl_branches" "$gl_tags" | grep -v '^$' | sort)"
  missing_refs="$(comm -23 <(printf '%s\n' "$gh_refs") <(printf '%s\n' "$gl_refs") 2>/dev/null)"
  extra_refs="$(comm -13 <(printf '%s\n' "$gh_refs") <(printf '%s\n' "$gl_refs") 2>/dev/null)"

  local changed=0 reason=""
  local gl_head_branch extra_prunable extra_prunable_tags
  gl_head_branch="$(gl_ls_remote_symref "$repo")"
  # Branches that GitLab has but GitHub does not. The GitLab default branch is
  # excluded: GitLab refuses to delete it, so it can never be pruned.
  extra_prunable="$(printf '%s\n' "$extra_refs" | awk -v d="refs/heads/$gl_head_branch" '$2 ~ /^refs\/heads\// && $2 != d {print}')"
  extra_prunable_tags="$(printf '%s\n' "$extra_refs" | awk '$2 ~ /^refs\/tags\// {print}')"

  if [ "$project_exists" -eq 0 ]; then
    changed=1; reason="no GitLab project"
  else
    if [ -n "$missing_refs" ]; then
      changed=1; reason="$(printf '%s' "$missing_refs" | wc -l | tr -d ' ') ref(s) missing or different"
    elif { [ -n "$extra_prunable" ] && [ "$PRUNE_BRANCHES" -eq 1 ]; } || { [ -n "$extra_prunable_tags" ] && [ "$PRUNE_TAGS" -eq 1 ]; }; then
      changed=1; reason="extra GitLab branch(es) to prune"
    elif [ "$FORCE" -eq 1 ]; then
      changed=1; reason="forced"
    fi
  fi

  local gh_head="" gl_head=""
  gh_head="$(printf '%s\n' "$gh_branches" | awk -v r="refs/heads/$default_branch" '$2==r {print $1; exit}')"
  [ -z "$gh_head" ] && gh_head="$(printf '%s\n' "$gh_branches" | awk 'NR==1 {print $1}')"
  gl_head="$(printf '%s\n' "$gl_branches" | awk -v r="refs/heads/$default_branch" '$2==r {print $1; exit}')"

  if [ "$changed" -eq 0 ]; then
    # Nothing to push, but the visibility may still need correcting.
    if [ -n "$GITLAB_TOKEN" ]; then
      align_visibility "$repo" "$project_id" "$want_visibility" "$gl_visibility"
    fi
    printf 'in-sync|%s\n' "$repo" > "$result"
    printf 'in sync @ %s\n' "${gh_head:0:12}" > "$res_file"
    return 0
  fi

  if [ "$VISIBILITY_ONLY" -eq 1 ]; then
    if [ -n "$GITLAB_TOKEN" ]; then
      align_visibility "$repo" "$project_id" "$want_visibility" "$gl_visibility"
    fi
    printf 'in-sync|visibility checked for %s\n' "$repo" > "$result"
    printf 'visibility checked\n' > "$res_file"
    return 0
  fi

  # ---- Create the project if it is missing --------------------------------
  if [ "$project_exists" -eq 0 ]; then
    if [ "$CREATE_MISSING" -eq 0 ]; then
      printf 'missing|no GitLab project (creation disabled)\n' > "$result"
      printf 'missing GitLab project\n' > "$res_file"
      return 0
    fi
    if [ -z "$GITLAB_TOKEN" ] || [ "$API_DISABLED" -eq 1 ]; then
      # Pushing over SSH creates the project implicitly (as a private project).
      if [ "$GL_TRANSPORT" != "ssh" ]; then
        printf 'missing|no GitLab project and no GITLAB_TOKEN\n' > "$result"
        printf 'missing GitLab project; set GITLAB_TOKEN to create it\n' > "$res_file"
        return 0
      fi
      created_implicitly=1
      log "create $GL_NAMESPACE/$repo implicitly via SSH push (private)"
    else
      local ns_id body code
      ns_id="$(gl_namespace_id)"
      if [ -z "$ns_id" ]; then
        printf 'error|could not resolve namespace %s\n' "$GL_NAMESPACE" > "$result"
        printf 'namespace not found\n' > "$res_file"
        return 0
      fi
      body="$(printf '{"name":%s,"path":%s,"namespace_id":%s,"visibility":"%s","initialize_with_readme":false,"import_url":null}' \
        "$(json_str "$repo")" "$(json_str "$repo")" "$ns_id" "${want_visibility:-private}")"
      if [ "$DRY_RUN" -eq 1 ]; then
        printf 'created|would create %s/%s as %s\n' "$GL_NAMESPACE" "$repo" "$want_visibility" > "$result"
        printf 'would create project (%s)\n' "$want_visibility" > "$res_file"
        return 0
      fi
      code="$(gl_api POST "/projects" "$body")"
      if [ "$code" = "201" ] || [ "$code" = "200" ]; then
        project_exists=1
        project_id="$(json_field "$API_BODY" '.id')"
        gl_visibility="$(json_field "$API_BODY" '.visibility')"
        gl_default_branch="$(json_field "$API_BODY" '.default_branch')"
        log "created $GL_NAMESPACE/$repo ($want_visibility, id=$project_id)"
      else
        printf 'error|create failed (HTTP %s): %s\n' "$code" "$(head -c 200 "$API_BODY" | tr -d '\n')" > "$result"
        printf 'project creation failed (HTTP %s)\n' "$code" > "$res_file"
        return 0
      fi
    fi
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    printf 'updated|would push %s -> %s (%s)\n' "$repo" "$GL_NAMESPACE/$repo" "$reason" > "$result"
    printf 'would push: %s\n' "$reason" > "$res_file"
    return 0
  fi

  # ---- Push ---------------------------------------------------------------
  local cache="$CACHE_DIR/$GH_OWNER/$repo.git"
  local out rc
  if [ ! -d "$cache" ]; then
    log "cloning $repo (first time)"
    if ! git clone --mirror --quiet "$(gh_url "$repo")" "$cache" >/dev/null 2>&1; then
      printf 'error|clone failed for %s\n' "$repo" > "$result"
      printf 'clone failed\n' > "$res_file"
      return 0
    fi
    # git clone --mirror does not fetch LFS objects; pull them explicitly.
    if command -v git-lfs >/dev/null 2>&1 || git lfs version >/dev/null 2>&1; then
      if git --git-dir="$cache" show HEAD:.gitattributes 2>/dev/null | grep -qi 'filter=lfs'; then
        log "fetching LFS objects for $repo"
        git --git-dir="$cache" lfs fetch --all origin >/dev/null 2>&1
      fi
    fi
  else
    if ! git --git-dir="$cache" fetch --prune --tags --quiet origin \
        '+refs/heads/*:refs/heads/*' >/dev/null 2>&1; then
      printf 'error|fetch failed for %s\n' "$repo" > "$result"
      printf 'fetch failed\n' > "$res_file"
      return 0
    fi
  fi

  if git --git-dir="$cache" remote get-url gitlab >/dev/null 2>&1; then
    git --git-dir="$cache" remote set-url gitlab "$(gl_url "$repo")"
  else
    git --git-dir="$cache" remote add gitlab "$(gl_url "$repo")"
  fi

  local push_args=(--force)
  # Never prune GitLab's default branch: GitLab rejects deleting it.
  local gl_head_branch prune_branches="$PRUNE_BRANCHES"
  gl_head_branch="$(gl_ls_remote_symref "$repo")"
  if [ -n "$gl_head_branch" ] && ! printf '%s\n' "$gh_branches" | awk -v r="refs/heads/$gl_head_branch" '$2==r {found=1} END{exit !found}'; then
    prune_branches=0
    warn "not pruning $repo: GitLab default branch '$gl_head_branch' does not exist on GitHub"
  fi
  [ "$prune_branches" -eq 1 ] && push_args+=(--prune)
  [ "$PRUNE_TAGS" -eq 1 ] && push_args+=(--prune-tags)
  push_args+=(gitlab 'refs/heads/*:refs/heads/*' 'refs/tags/*:refs/tags/*')

  local blocked_by_protection=0
  out="$(git --git-dir="$cache" push "${push_args[@]}" 2>&1)"; rc=$?
  if [ $rc -ne 0 ]; then
    local out_force="$out"
    if printf '%s' "$out" | grep -qi 'protected branch'; then
      blocked_by_protection=1
      warn "push to $repo blocked: protected branch on GitLab"
      # A protected branch cannot be force pushed. Without a token the best
      # possible outcome is a fast-forward push of the other branches.
      out="$(git --git-dir="$cache" push gitlab 'refs/heads/*:refs/heads/*' 2>&1)"; rc=$?
      if [ $rc -eq 0 ]; then
        blocked_by_protection=0
        out=""
      else
        out="$out_force"
        rc=1
      fi
    fi
    if [ $rc -ne 0 ] && [ -n "$GITLAB_TOKEN" ] && [ -n "$project_id" ]; then
      # With a token the protected branch can be unprotected and the push retried.
      local code branch
      for branch in "$default_branch" master main; do
        [ -z "$branch" ] && continue
        code="$(gl_api DELETE "/projects/$project_id/protected_branches/$(urlenc "$branch")")"
        if [ "$code" = "204" ] || [ "$code" = "200" ]; then
          log "unprotected $branch on $repo, retrying push"
          out="$(git --git-dir="$cache" push "${push_args[@]}" 2>&1)"; rc=$?
          blocked_by_protection=0
          [ $rc -eq 0 ] && break
        fi
      done
    fi
    if [ $rc -ne 0 ]; then
      local reason
      reason="$(printf '%s' "$out" | grep -iE 'GitLab:|protected branch|pre-receive hook declined' | grep -vi 'hint:' | head -3 | tr '\n' ' ' | sed 's/remote: //g')"
      [ -z "$reason" ] && reason="$(printf '%s' "$out" | grep -v '^hint:' | tail -2 | tr '\n' ' ')"
      if [ "$blocked_by_protection" -eq 1 ]; then
        reason="$reason  -> unprotect the branch on GitLab (Settings > Repository > Protected branches) or run with GITLAB_TOKEN"
      fi
      printf 'error|push failed: %s\n' "$repo" > "$result"
      printf 'push failed: %s\n' "$reason" > "$res_file"
      return 0
    fi
  fi

  # ---- Verify -------------------------------------------------------------
  # Every GitHub ref must now exist on GitLab with the same SHA. Extra
  # GitLab branches are not an error, they are simply not mirrored.
  gl_ls="$(gl_ls_remote "$repo")"
  gl_branches="$(printf '%s\n' "$gl_ls" | awk '$2 ~ /^refs\/heads\// {print $1" "$2}' | sort -k2)"
  gl_tags="$(printf '%s\n' "$gl_ls" | awk '$2 ~ /^refs\/tags\// && $2 !~ /\^\{\}$/ {print $1" "$2}' | sort -k2)"
  gl_refs="$(printf '%s\n%s\n' "$gl_branches" "$gl_tags" | grep -v '^$' | sort)"
  missing_refs="$(comm -23 <(printf '%s\n' "$gh_refs") <(printf '%s\n' "$gl_refs") 2>/dev/null)"
  if [ -n "$missing_refs" ]; then
    if [ "$blocked_by_protection" -eq 1 ]; then
      printf 'error|%s is protected on GitLab and cannot be force pushed\n' "$repo" > "$result"
      printf 'protected branch blocks the overwrite; unprotect it or use GITLAB_TOKEN\n' > "$res_file"
    else
      printf 'error|verification failed for %s (still differs)\n' "$repo" > "$result"
      printf 'verification failed: %s\n' "$(printf '%s' "$missing_refs" | awk '{print $2}' | tr '\n' ' ')" > "$res_file"
    fi
    return 0
  fi

  # ---- Align metadata (needs a token) --------------------------------------
  if [ -n "$GITLAB_TOKEN" ] && [ -n "$project_id" ]; then
    align_visibility "$repo" "$project_id" "$want_visibility" "$gl_visibility"
    if [ "$gl_default_branch" != "$default_branch" ]; then
      gl_api PUT "/projects/$project_id" "{\"default_branch\":\"$default_branch\"}" >/dev/null
      log "default branch $repo -> $default_branch"
    fi
  elif [ "$want_visibility" = "public" ]; then
    # Without a token the visibility cannot be corrected; report it once.
    if [ "$created_implicitly" -eq 1 ]; then
      printf 'warning|%s is public on GitHub but was created as private (set GITLAB_TOKEN to make it public)\n' "$repo" >> "$WORKDIR/warnings.txt"
    elif [ -n "$gl_visibility" ] && [ "$gl_visibility" != "public" ]; then
      printf 'warning|%s is public on GitHub but %s on GitLab (set GITLAB_TOKEN to change it)\n' "$repo" "$gl_visibility" >> "$WORKDIR/warnings.txt"
    fi
  fi

  printf 'updated|pushed %s -> %s (%s)\n' "$repo" "$GL_NAMESPACE/$repo" "$reason" > "$result"
  printf 'pushed: %s\n' "$reason" > "$res_file"
  return 0
}

# --------------------------------------------------------------------------
# Main
# --------------------------------------------------------------------------
probe_transports

log "listing GitHub repositories of $GH_OWNER"
REPO_LIST="$WORKDIR/repos.tsv"
if ! list_github_repos > "$REPO_LIST"; then
  err "could not list GitHub repositories"
  exit 1
fi

TOTAL=0; SKIPPED_FORK=0; SKIPPED_ARCH=0; SKIPPED_FILTER=0
ACTIVE="$WORKDIR/active.tsv"
: > "$ACTIVE"
while IFS=$'\t' read -r name vis branch fork arch; do
  [ -z "$name" ] && continue
  vis="$(printf '%s' "$vis" | tr 'A-Z' 'a-z')"   # GitHub reports PUBLIC/PRIVATE
  TOTAL=$((TOTAL + 1))
  if [ "$fork" = "1" ] && [ "$INCLUDE_FORKS" -eq 0 ]; then SKIPPED_FORK=$((SKIPPED_FORK + 1)); continue; fi
  if [ "$arch" = "1" ] && [ "$INCLUDE_ARCHIVED" -eq 0 ]; then SKIPPED_ARCH=$((SKIPPED_ARCH + 1)); continue; fi
  if [ -n "$ONLY" ] && ! matches_any "$ONLY" "$name"; then SKIPPED_FILTER=$((SKIPPED_FILTER + 1)); continue; fi
  if [ -n "$SKIP" ] && matches_any "$SKIP" "$name"; then SKIPPED_FILTER=$((SKIPPED_FILTER + 1)); continue; fi
  [ -z "$branch" ] && branch="main"
  printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$vis" "$branch" "$fork" "$arch" >> "$ACTIVE"
done < "$REPO_LIST"

log "$TOTAL repositories found, $(wc -l < "$ACTIVE" | tr -d ' ') to process"
if [ "$SKIPPED_FORK" -gt 0 ] || [ "$SKIPPED_ARCH" -gt 0 ] || [ "$SKIPPED_FILTER" -gt 0 ]; then
  log "skipped: $SKIPPED_FORK forks, $SKIPPED_ARCH archived, $SKIPPED_FILTER filtered"
fi
[ "$DRY_RUN" -eq 1 ] && warn "dry-run: nothing will be changed"

# --- run the workers -------------------------------------------------------
idx=0
pids=""

while IFS=$'\t' read -r name vis branch fork arch; do
  [ -z "$name" ] && continue
  idx=$((idx + 1))

  # Keep at most $JOBS workers running (bash 3.2 has no `wait -n`).
  while [ "$(printf '%s\n' $pids | grep -c '[0-9]')" -ge "$JOBS" ]; do
    oldest="$(printf '%s\n' $pids | head -1)"
    [ -z "$oldest" ] && break
    wait "$oldest" 2>/dev/null
    pids="$(printf '%s\n' $pids | tail -n +2 | tr '\n' ' ')"
  done

  process_repo "$name" "$vis" "$branch" "$fork" "$arch" "$idx" &
  pids="$pids $!"
done < "$ACTIVE"

for pid in $pids; do wait "$pid" 2>/dev/null; done

# --- report ----------------------------------------------------------------
IN_SYNC=0; UPDATED=0; CREATED=0; MISSING=0; SKIPPED=0; ERRORS=0; DIFFERENT=0
REPORT_TMP="$WORKDIR/report.tsv"
printf 'repo\tgithub_visibility\tstatus\tdetail\n' > "$REPORT_TMP"
i=0
while IFS=$'\t' read -r name vis branch fork arch; do
  [ -z "$name" ] && continue
  i=$((i + 1))
  status=""; detail=""
  if [ -f "$WORKDIR/results/$i.status" ]; then
    status="$(cut -d'|' -f1 "$WORKDIR/results/$i.status")"
    detail="$(cut -d'|' -f2- "$WORKDIR/results/$i.status")"
  else
    status="error"; detail="no result produced"
  fi
  [ -f "$WORKDIR/results/$i.detail" ] && detail="$detail  ($(cat "$WORKDIR/results/$i.detail"))"
  case "$status" in
    in-sync) IN_SYNC=$((IN_SYNC + 1)) ;;
    updated) UPDATED=$((UPDATED + 1)); DIFFERENT=$((DIFFERENT + 1)) ;;
    created) CREATED=$((CREATED + 1)); DIFFERENT=$((DIFFERENT + 1)) ;;
    missing) MISSING=$((MISSING + 1)); DIFFERENT=$((DIFFERENT + 1)) ;;
    skipped) SKIPPED=$((SKIPPED + 1)) ;;
    error)   ERRORS=$((ERRORS + 1)); DIFFERENT=$((DIFFERENT + 1)) ;;
  esac
  printf '%s\t%s\t%s\t%s\n' "$name" "$vis" "$status" "$detail" >> "$REPORT_TMP"
done < "$ACTIVE"

printf '\n%s%sSummary%s\n' "$C_BLD" "$C_BLU" "$C_RST"
printf '  scanned        %s\n' "$TOTAL"
printf '  in sync        %s%s%s\n' "$C_GRN" "$IN_SYNC" "$C_RST"
printf '  pushed         %s%s%s\n' "$C_GRN" "$UPDATED" "$C_RST"
printf '  created        %s%s%s\n' "$C_GRN" "$CREATED" "$C_RST"
printf '  missing        %s%s%s\n' "$C_YEL" "$MISSING" "$C_RST"
printf '  skipped        %s\n' "$SKIPPED"
printf '  errors         %s%s%s\n' "$([ "$ERRORS" -gt 0 ] && printf '%s' "$C_RED")" "$ERRORS" "$C_RST"

# show the interesting rows
printf '\n%sChanged repositories%s\n' "$C_BLD" "$C_RST"
awk -F'\t' 'NR>1 && $3!="in-sync" && $3!="skipped" {printf "  %-12s %-38s %s\n", $3, $1, $4}' "$REPORT_TMP"

if [ -s "$WORKDIR/warnings.txt" ]; then
  printf '\n%sWarnings%s\n' "$C_BLD" "$C_RST"
  sort -u "$WORKDIR/warnings.txt" | while IFS= read -r w; do
    printf '  %s\n' "${w#warning|}"
  done
fi

if [ -n "$REPORT_FILE" ]; then
  cp "$REPORT_TMP" "$REPORT_FILE"
  log "report written to $REPORT_FILE"
fi

if [ "$ERRORS" -gt 0 ]; then exit 1; fi
if [ "$CHECK_ONLY" -eq 1 ] && [ "$DIFFERENT" -gt 0 ]; then exit 3; fi
exit 0
