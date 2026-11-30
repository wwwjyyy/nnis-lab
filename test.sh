#!/usr/bin/env bash
# Run as httpd. Compatible with Bash 4.x / older Git (no switch or worktree).
# Usage: bash /home/httpd/lab-refresh.sh lab1 clone REPOSITORY_URL
#        bash /home/httpd/lab-refresh.sh lab1 update
#        bash /home/httpd/lab-refresh.sh lab1 copy
# clone: download afresh; update: fetch into existing cache; copy: offline.
# Every successful invocation REPLACES the selected lab directory completely.
# Cache contains committed Git data; work directories contain files, not .git.
# No compilation, process termination, or grades.txt restoration is performed.
# Repository root must contain the selected lab's files. No submodules/LFS.
set -euo pipefail

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }
usage() {
    cat <<'EOF'
Usage: lab-refresh.sh {lab1|lab2|lab3|lab4} {clone|update|copy} [REPOSITORY_URL]
  clone   Re-download the branch, replace its cache, restore work directory.
  update  Fetch the branch into its cache, restore work directory.
  copy    Restore from cached commit without using the network (default).
Examples:
  bash /home/httpd/lab-refresh.sh lab1 clone https://github.com/USER/REPO.git
  bash /home/httpd/lab-refresh.sh lab1 update
  bash /home/httpd/lab-refresh.sh lab1 copy
REPOSITORY_URL can also be supplied by LAB_REPO_URL for clone.
LAB_HOME defaults to /home/httpd. All work-directory changes will be discarded.
EOF
}

if [[ ${1:-} == -h || ${1:-} == --help ]]; then usage; exit 0; fi
[[ $# -ge 1 && $# -le 3 ]] || { usage; exit 1; }
lab=$1
mode=${2:-copy}
# Four independently configurable branch mappings:
case "$lab" in
    lab1) branch=lab1 ;;
    lab2) branch=lab2 ;;
    lab3) branch=lab3 ;;
    lab4) branch=lab4 ;;
    *) die 'Lab must be lab1, lab2, lab3, or lab4.' ;;
esac
case "$mode" in clone|update|copy) ;; *) die 'Mode must be clone, update, or copy.' ;; esac
[[ $mode == clone || $# -lt 3 ]] || die 'Repository URL is only accepted with clone.'
repo=${3:-${LAB_REPO_URL:-}}
if [[ $mode == clone ]]; then
    [[ -n $repo && $repo != -* ]] || die 'Supply a repository URL for clone.'
fi
for cmd in git awk mktemp flock; do
    command -v "$cmd" >/dev/null 2>&1 || die "Missing command: $cmd"
done
base=${LAB_HOME:-/home/httpd}
[[ $base == /* && -d $base ]] || die 'LAB_HOME must be an existing absolute directory.'
base=$(cd -- "$base" && pwd -P)
[[ $base != / ]] || die 'LAB_HOME must not be /.'
work="$base/$lab"
cache_root="$base/.lab-cache"
cache="$cache_root/$lab.git"
[[ ! -L $work && ! -L $cache_root && ! -L $cache ]] || die 'Work/cache paths must not be symbolic links.'
[[ ! -e $work || -d $work ]] || die 'Work path exists but is not a directory.'
[[ ! -L $base/.lab-refresh.lock ]] || die 'Lock path must not be a symbolic link.'
exec 9>"$base/.lab-refresh.lock"
flock -n 9 || die 'Another refresh is running.'
mkdir -p -- "$cache_root"

stage=''
build=''
old_work=''
old_cache=''
cleanup() {
    status=$?
    trap - EXIT
    # Roll back directory swaps on failure; retain backups if rollback fails.
    if [[ -n $old_work && -d $old_work/tree ]]; then
        if [[ ! -e $work ]]; then mv -- "$old_work/tree" "$work" || true; fi
        if [[ -d $old_work/tree ]]; then
            printf 'Retained old work directory: %s/tree\n' "$old_work" >&2
        else rmdir -- "$old_work" || true; fi
    fi
    if [[ -n $old_cache && -d $old_cache/repo.git ]]; then
        if [[ ! -e $cache ]]; then mv -- "$old_cache/repo.git" "$cache" || true; fi
        if [[ -d $old_cache/repo.git ]]; then
            printf 'Retained old cache: %s/repo.git\n' "$old_cache" >&2
        else rmdir -- "$old_cache" || true; fi
    fi
    [[ -z $stage ]] || rm -rf -- "$stage"
    [[ -z $build ]] || rm -rf -- "$build"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

source_cache=$cache
if [[ $mode == clone ]]; then
    build=$(mktemp -d "$cache_root/.build-$lab.XXXXXX")
    git clone --bare --single-branch --branch "$branch" -- "$repo" "$build/repo.git"
    source_cache="$build/repo.git"
else
    [[ -d $cache ]] || die "No cache for $lab. Run clone first."
    [[ $(git --git-dir="$cache" rev-parse --is-bare-repository) == true ]] || die 'Invalid cache.'
    if [[ $mode == update ]]; then
        git --git-dir="$cache" fetch --no-tags origin "+refs/heads/$branch:refs/heads/$branch"
    fi
fi

commit=$(git --git-dir="$source_cache" rev-parse --verify "refs/heads/$branch^{commit}")
# Export committed files through an isolated index, without .git metadata.
# Unlike git archive, this does not omit files marked export-ignore.
stage=$(mktemp -d "$base/.new-$lab.XXXXXX")
if git --git-dir="$source_cache" ls-tree -r "$commit" | awk '$1 == "160000" {found=1} END {exit !found}'; then
    die 'Submodules require separate initialization and are not supported by this script.'
fi
index_dir=$(mktemp -d "$stage/.index.XXXXXX")
GIT_INDEX_FILE="$index_dir/index" git --git-dir="$source_cache" read-tree "$commit"
GIT_INDEX_FILE="$index_dir/index" git --git-dir="$source_cache" --work-tree="$stage" checkout-index --all --prefix="$stage/"
rm -rf -- "$index_dir"

if [[ $mode == clone ]]; then
    if [[ -e $cache ]]; then
        old_cache=$(mktemp -d "$cache_root/.old-$lab.XXXXXX")
        mv -- "$cache" "$old_cache/repo.git"
    fi
    mv -- "$source_cache" "$cache"
    if [[ -n $old_cache ]]; then rm -rf -- "$old_cache"; old_cache=''; fi
fi

# Only now replace the work directory; failed downloads/copies preserve it.
if [[ -d $work ]]; then
    old_work=$(mktemp -d "$base/.old-$lab.XXXXXX")
    mv -- "$work" "$old_work/tree"
fi
mv -- "$stage" "$work"
stage=''
if [[ -n $old_work ]]; then rm -rf -- "$old_work"; old_work=''; fi
printf 'Ready: %s\nBranch: %s\nCommit: %s\nMode: %s\n' "$work" "$branch" "$commit" "$mode"
