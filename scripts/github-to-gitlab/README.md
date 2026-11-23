# gh2gl.sh — GitHub ➜ GitLab mirror

Mirrors your GitHub repositories into GitLab and keeps them in sync.
**Nothing is pushed unless the refs actually differ.**

## How it works

For every repository of the GitHub owner it:

1. lists the repos (via `gh` — private repos included),
2. compares every branch and tag SHA between GitHub and GitLab,
3. does nothing when they match,
4. otherwise force-pushes the GitHub state over the GitLab project (GitHub is
   the source of truth; GitLab is overwritten),
5. re-reads the GitLab refs and verifies that the push actually landed.

Missing GitLab projects are created. Pushing uses SSH
(`git@gitlab.com:ozkanpakdil/repo.git`), so **no token is needed to push**.
A `GITLAB_TOKEN` is only required to create projects through the API and to
set the visibility (public/private) and the default branch.

## Quick start

```bash
# everything (public + private, including forks)
./gh2gl.sh

# what would change, without changing anything
./gh2gl.sh --dry-run

# only your own public repos, no forks, no private repos
./gh2gl.sh --no-forks --private-as skip

# only the repos that need it
./gh2gl.sh --only my-repo --only other-repo

# exit code 3 when something is out of sync (for CI)
./gh2gl.sh --check
```

## Requirements

| Tool | Purpose | Required |
|------|---------|----------|
| `git` | clone / push | yes |
| `curl` | GitLab API | yes |
| `gh` | list GitHub repos (incl. private) | yes, or set `GITHUB_TOKEN` |
| SSH key on GitHub + GitLab | push | for pushing |
| `GITLAB_TOKEN` | create projects, set visibility | only for those |

## Private repositories

`--private-as` decides what happens to private GitHub repos:

| Mode | Effect |
|------|--------|
| `mirror` (default) | imported as **private** |
| `private` | imported as **private** |
| `public` | imported as **public** |
| `skip` | **not imported at all** |

Public GitHub repos are always imported as public — unless the project is
created by an SSH push without a token, in which case GitLab creates it as
private. Fix that with a token:

```bash
GITLAB_TOKEN=glpat-xxx ./gh2gl.sh --visibility-only
```

## Protected branches

GitLab blocks force pushes to protected branches. The script detects this and
reports it. Two ways to fix it:

* unprotect the branch on GitLab — *Settings › Repository › Protected branches*;
* or give the script a token: it then unprotects the branch and retries
  (`api` scope required).

```bash
GITLAB_TOKEN=glpat-xxx ./gh2gl.sh --only CommandRunner
```

## Options

```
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
```

Environment: `GH_OWNER`, `GL_HOST`, `GL_NAMESPACE`, `GITLAB_TOKEN`,
`GITHUB_TOKEN`, `CACHE_DIR`, `JOBS`, `PRIVATE_AS`.

## Notes

* **Pruning** deletes GitLab branches that no longer exist on GitHub (tags are
  kept unless `--prune-tags` is given). GitLab's default branch is never
  deleted.
* **Extra GitLab branches are kept.** Only refs that GitHub has are mirrored;
  a branch that exists solely on GitLab (e.g. a Pages branch) is not removed
  unless `--prune` applies to it.
* The **local mirror cache** lives in `~/.cache/gh2gl` (override with
  `CACHE_DIR`). It makes repeated runs fast; delete it freely.
* Repositories with **no commits** on GitHub are skipped.
* **Git LFS** objects are fetched for repos that use LFS.

## Exit codes

| Code | Meaning |
|------|---------|
| 0 | success |
| 1 | at least one repository failed |
| 2 | bad usage |
| 3 | differences found in `--check` mode |
