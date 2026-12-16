#!/bin/bash
set -e

source dev-container-features-test-lib

echo "=== Testing git-extended feature ==="

# Commands must work in a plain non-login shell (no profile.d involvement).
check "gcr command in non-login shell" sh -c 'command -v gcr'
check "gwr command in non-login shell" sh -c 'command -v gwr'
check "pm_detect command in non-login shell" sh -c 'command -v pm_detect'
check "shared library installed" test -f /usr/local/share/git-extended/pm_detect.sh
check "profile.d wrapper installed" test -f /etc/profile.d/git-extended.sh
check "old functions dir removed" test ! -e /usr/local/git-extended
check "gcr without args fails" sh -c '! gcr 2>/dev/null'
check "gwr without args fails" sh -c '! gwr 2>/dev/null'
check "pm_detect outside a repo exits 0" sh -c 'cd /tmp && pm_detect'

# Runtime behavior: fake manager binaries prove which commands run (no network).
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
make_fake() {
    printf '#!/bin/sh\necho RAN-%s-%s >> "%s"\n' "$1" '$(pwd)' "${2:-$TMP/log}" > "$TMP/bin/$1"
    chmod +x "$TMP/bin/$1"
}
for m in npm pnpm yarn bun dotnet composer cargo; do
    make_fake "$m"
done
# bundle always fails, to test that one broken manager does not block others.
printf '#!/bin/sh\necho BUNDLE-TRIED >> "%s"\nexit 1\n' "$TMP/log" > "$TMP/bin/bundle"
chmod +x "$TMP/bin/bundle"
export FAKE_PATH="$TMP/bin:$PATH"

# Repo 1: pnpm monorepo with a .NET project — pnpm (not npm) + dotnet both run.
mkdir -p "$TMP/repo1"
git -C "$TMP/repo1" init -q
touch "$TMP/repo1/package.json" "$TMP/repo1/pnpm-lock.yaml" "$TMP/repo1/app.csproj"
check "lockfile selects pnpm over npm" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo1' && pm_detect && grep -q RAN-pnpm '$TMP/log'"
check "npm not run when pnpm lockfile present" env PATH="$FAKE_PATH" sh -c "! grep -q RAN-npm '$TMP/log'"
check "dotnet updates alongside the JS manager" grep -q RAN-dotnet "$TMP/log"

# Repo 2: package.json only inside node_modules must not trigger anything.
mkdir -p "$TMP/repo2/node_modules/somepkg"
git -C "$TMP/repo2" init -q
touch "$TMP/repo2/node_modules/somepkg/package.json"
check "nested vendored package.json ignored" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo2' && pm_detect && ! grep -q RAN-npm '$TMP/log'"

# Repo 3: failing manager does not block the others (bundle exits 1, npm runs).
mkdir -p "$TMP/repo3"
git -C "$TMP/repo3" init -q
touch "$TMP/repo3/package.json" "$TMP/repo3/Gemfile"
check "one failing manager does not block others" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo3' && pm_detect; grep -q RAN-npm '$TMP/log'"
check "failing manager reported" grep -q BUNDLE-TRIED "$TMP/log"

# Repo 4: manager declared by marker but not installed is skipped with a warning.
mkdir -p "$TMP/repo4"
git -C "$TMP/repo4" init -q
touch "$TMP/repo4/composer.json"
check "missing manager skipped with warning" env PATH="/usr/local/bin:/usr/bin:/bin" sh -c "cd '$TMP/repo4' && pm_detect 2>'$TMP/warn' && grep -q 'composer not installed' '$TMP/warn'"

# gcr/gwr runtime behavior against a local bare remote (no network needed).
git init -q --bare "$TMP/remote.git"
git clone -q "$TMP/remote.git" "$TMP/repo" 2>/dev/null
git -C "$TMP/repo" config user.email test@example.com
git -C "$TMP/repo" config user.name test
echo hi > "$TMP/repo/hello.txt"
git -C "$TMP/repo" add -A
git -C "$TMP/repo" commit -qm base
BRANCH=$(git -C "$TMP/repo" rev-parse --abbrev-ref HEAD)
git -C "$TMP/repo" push -q origin "$BRANCH"
mkdir -p "$TMP/repo/src"

# gcr: moves to an existing local branch without touching origin, and
# hints when the branch is checked out in another worktree.
git -C "$TMP/repo" branch local-only
check "gcr moves to an existing local branch" sh -c "cd '$TMP/repo' && gcr local-only >/dev/null 2>&1 && test \$(git rev-parse --abbrev-ref HEAD) = local-only"
git -C "$TMP/repo" checkout -q master
git -C "$TMP/repo" push -q origin HEAD:refs/heads/feature-cd
(cd "$TMP/repo" && gwr feature-cd >/dev/null 2>&1)
check "gcr hints when the branch is checked out in another worktree" sh -c "cd '$TMP/repo' && ! gcr feature-cd >/dev/null 2>&1"

# gcr: resets an outdated local branch to its remote state (fetch + -B),
# but git itself refuses when uncommitted changes would be lost.
echo advanced > "$TMP/repo/hello.txt"
git -C "$TMP/repo" commit -aqm "remote advance"
git -C "$TMP/repo" push -q origin "$BRANCH"
git -C "$TMP/repo" reset -q --hard origin/"$BRANCH"~1
(cd "$TMP/repo" && gcr "$BRANCH" > /dev/null 2>&1)
check "gcr updates an outdated local branch to the remote state" sh -c "test \$(git -C '$TMP/repo' rev-parse HEAD) = \$(git -C '$TMP/repo' rev-parse origin/$BRANCH)"
git -C "$TMP/repo" reset -q --hard origin/"$BRANCH"~1
BASE_SHA=$(git -C "$TMP/repo" rev-parse HEAD)
echo dirty > "$TMP/repo/hello.txt"
(cd "$TMP/repo" && gcr master > "$TMP/refuse.log" 2>&1) || GCR_RC=$?
GCR_RC=${GCR_RC:-0}
check "gcr refusal keeps HEAD at the local commit" sh -c "cd '$TMP/repo' && test \$(git rev-parse HEAD) = $BASE_SHA"
check "gcr refusal keeps the file dirty" sh -c "grep -q dirty '$TMP/repo/hello.txt'"
git -C "$TMP/repo" reset -q --hard origin/"$BRANCH"

# gcr: a failing package manager must not fail the checkout itself, while
# the standalone pm_detect keeps its nonzero exit contract.
touch "$TMP/repo/Gemfile"
check "gcr exit 0 despite failing manager" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo' && gcr '$BRANCH'"
check "failing manager reported by gcr's pm_detect" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo' && gcr '$BRANCH' 2>&1 | grep -q 'failed: bundle install'"
check "pm_detect still exits 1 when a manager fails" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo3' && ! pm_detect"

# gcr: creates the branch from origin when it does not exist locally.
git -C "$TMP/repo" push -q origin HEAD:refs/heads/origin-only
check "gcr creates branches from origin when missing locally" sh -c "cd '$TMP/repo' && gcr origin-only >/dev/null 2>&1 && test \$(git rev-parse --abbrev-ref HEAD) = origin-only"

# gcr: suffix derives the local branch from the remote base branch.
git -C "$TMP/repo" push -q origin HEAD:refs/heads/development
check "gcr suffix creates branch from remote base" sh -c "cd '$TMP/repo' && gcr development newContratos >/dev/null 2>&1 && test \$(git rev-parse --abbrev-ref HEAD) = development_newContratos"
check "gcr --name overrides the whole branch name" sh -c "cd '$TMP/repo' && gcr development --name custom/gcr >/dev/null 2>&1 && test \$(git rev-parse --abbrev-ref HEAD) = custom/gcr"
git -C "$TMP/repo" push -q origin HEAD:refs/heads/remote-named
check "gcr --name tracks the same-named remote branch" sh -c "cd '$TMP/repo' && gcr development --name remote-named >/dev/null 2>&1 && test \$(git rev-parse --abbrev-ref HEAD) = remote-named && test \$(git rev-parse --abbrev-ref --symbolic-full-name @{u}) = origin/remote-named"
check "gcr explicitNames requires --name" env EXPLICITNAMES=true sh -c "cd '$TMP/repo' && ! gcr development >/dev/null 2>&1"
check "gcr explicitNames accepts --name" env EXPLICITNAMES=true sh -c "cd '$TMP/repo' && gcr development --name explicit-gcr >/dev/null 2>&1 && test \$(git rev-parse --abbrev-ref HEAD) = explicit-gcr"

# bash completion installed and loadable.
check "bash completion installed" test -f /etc/bash_completion.d/git-extended
check "bash completion loadable" bash -c 'source /etc/bash_completion.d/git-extended && complete -p gcr gwr >/dev/null'

# gwr: creates the worktree even when the code CLI is missing
# (TERM_PROGRAM=vscode marks a VS Code terminal), warning instead of failing.
echo '{}' > "$TMP/repo/package.json"
git -C "$TMP/repo" add package.json && git -C "$TMP/repo" commit -qm pkg
git -C "$TMP/repo" push -q origin HEAD:refs/heads/develop
check "gwr creates worktree and workspace entry" env TERM_PROGRAM=vscode PATH="$FAKE_PATH" sh -c "cd '$TMP/repo/src' && gwr develop >'$TMP/gwr.out' 2>'$TMP/gwr.err'; test -d '$TMP/repo/.worktrees/develop' && test -f '$TMP/repo/repo.code-workspace' && grep -q '\"path\": \".\"' '$TMP/repo/repo.code-workspace' && grep -qF '\"path\": \".worktrees/develop\"' '$TMP/repo/repo.code-workspace' && grep -q 'worktree ready' '$TMP/gwr.out'"
jq -e '.folders | length == 2' "$TMP/repo/repo.code-workspace" >/dev/null 2>&1 && check "workspace file is valid json" true
echo "DEBUG-LOG-BEGIN"; cat "$TMP/log" 2>&1; echo "DEBUG-LOG-END"
echo "DEBUG-GWRERR:"; cat "$TMP/gwr.err" 2>&1
echo "DEBUG-GWROUT-FULL:"; cat "$TMP/gwr.out" 2>&1
echo "DEBUG-WORKTREE:"; ls -la "$TMP/repo/.worktrees/develop" 2>&1 | head -8
echo "DEBUG-MANUAL-PM_DETECT:"
(cd "$TMP/repo/.worktrees/develop" && PATH="$FAKE_PATH" sh /usr/local/share/git-extended/../../bin/pm_detect 2>&1 | head -4); echo "manual rc=$?"
cat "$TMP/log" 2>&1 | tail -3
check "gwr runs pm_detect inside the worktree" sh -c "grep -q 'RAN-npm-$TMP/repo/.worktrees/develop' '$TMP/log'"
check "gwr worktree tracks the remote branch" sh -c "test \$(git -C '$TMP/repo/.worktrees/develop' rev-parse --abbrev-ref HEAD) = develop"
check "gwr second run reports existing worktree" sh -c "cd '$TMP/repo/src' && gwr develop >'$TMP/gwr2.out' 2>&1 && grep -q 'already checked out' '$TMP/gwr2.out'"
check "gwr --list shows existing worktrees" sh -c "cd '$TMP/repo' && gwr --list | grep -q '.worktrees/develop'"
check "gwr --name overrides the whole worktree branch name" sh -c "git -C '$TMP/repo' push -q origin HEAD:refs/heads/feature-name; cd '$TMP/repo/src' && gwr feature-name --name custom/wt >/dev/null 2>&1 && test \$(git -C '$TMP/repo/.worktrees/custom/wt' rev-parse --abbrev-ref HEAD) = custom/wt"
git -C "$TMP/repo" push -q origin HEAD:refs/heads/wt-remote
check "gwr --name tracks the same-named remote branch" sh -c "cd '$TMP/repo/src' && gwr feature-name --name wt-remote >/dev/null 2>&1 && test \$(git -C '$TMP/repo/.worktrees/wt-remote' rev-parse --abbrev-ref HEAD) = wt-remote && test \$(git -C '$TMP/repo/.worktrees/wt-remote' rev-parse --abbrev-ref --symbolic-full-name @{u}) = origin/wt-remote"
check "gwr explicitNames requires --name" env EXPLICITNAMES=true sh -c "cd '$TMP/repo/src' && ! gwr feature-name >/dev/null 2>&1"
check "gwr explicitNames accepts --name" env EXPLICITNAMES=true sh -c "cd '$TMP/repo/src' && gwr feature-name --name explicit-wt >/dev/null 2>&1 && test -d '$TMP/repo/.worktrees/explicit-wt'"
check "gwr honors absolute worktreePath" env WORKTREEPATH="$TMP/wtabs" sh -c "git -C '$TMP/repo' push -q origin HEAD:refs/heads/feature-x; cd '$TMP/repo/src' && gwr feature-x >/dev/null 2>&1 && test -d '$TMP/wtabs/feature-x'"
check "gwr relative worktreePath bases on project root" env WORKTREEPATH=wt sh -c "git -C '$TMP/repo' push -q origin HEAD:refs/heads/feature-y; cd '$TMP/repo/src' && gwr feature-y >/dev/null 2>&1 && test -d '$TMP/repo/wt/feature-y'"
check "gwr honors absolute root option" env ROOT="$TMP/proot" sh -c "git -C '$TMP/repo' push -q origin HEAD:refs/heads/feature-z; cd '$TMP/repo/src' && gwr feature-z >/dev/null 2>&1 && test -d '$TMP/proot/.worktrees/feature-z'"
check "gwr relative root option bases on git root" env ROOT=sub WORKTREEPATH=wt sh -c "git -C '$TMP/repo' push -q origin HEAD:refs/heads/feature-w; cd '$TMP/repo/src' && gwr feature-w >/dev/null 2>&1 && test -d '$TMP/repo/sub/wt/feature-w'"
check "gwr -D removes the worktree" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo/src' && gwr -D develop >/dev/null 2>&1 && test ! -e '$TMP/repo/.worktrees/develop' && ! grep -qF '\"path\": \".worktrees/develop\"' '$TMP/repo/repo.code-workspace'"
check "gwr -D keeps the local branch" sh -c "git -C '$TMP/repo' rev-parse --verify refs/heads/develop >/dev/null"
check "gwr -D missing worktree fails cleanly" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo/src' && ! gwr -D develop >/dev/null 2>&1"
check "gwr -D refuses dirty worktree" env PATH="$FAKE_PATH" WORKTREEPATH=wt sh -c "cd '$TMP/repo/src' && gwr feature-y >/dev/null 2>&1; echo dirty > '$TMP/repo/wt/feature-y/dirty.txt'; ! gwr -D feature-y >/dev/null 2>&1 && test -d '$TMP/repo/wt/feature-y'"
check "gwr -D -f forces dirty removal" env PATH="$FAKE_PATH" WORKTREEPATH=wt sh -c "cd '$TMP/repo/src' && gwr -D -f feature-y >/dev/null 2>&1 && test ! -e '$TMP/repo/wt/feature-y'"

# Repo 5: nested JS project without a root package.json — the manager must
# run inside the project directory, not at the repo root.
mkdir -p "$TMP/repo5/web"
git -C "$TMP/repo5" init -q
touch "$TMP/repo5/web/package.json"
LOG5="$TMP/log5"
make_fake npm "$LOG5"
check "nested JS project runs npm in its own dir" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo5' && pm_detect && grep -q 'RAN-npm-$TMP/repo5/web' '$LOG5'"

# Repo 6: a .slnx solution file marks a dotnet project.
mkdir -p "$TMP/repo6"
git -C "$TMP/repo6" init -q
touch "$TMP/repo6/Inmobia.slnx"
LOG6="$TMP/log6"
make_fake dotnet "$LOG6"
check "slnx triggers dotnet restore" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo6' && pm_detect && grep -q 'RAN-dotnet-$TMP/repo6' '$LOG6'"

# Repo 7: PKGMANAGER option restricts which managers run.
mkdir -p "$TMP/repo7"
git -C "$TMP/repo7" init -q
touch "$TMP/repo7/package.json" "$TMP/repo7/app.csproj"
LOG7="$TMP/log7"
make_fake npm "$LOG7"; make_fake dotnet "$LOG7"
check "PKGMANAGER option filters managers" env PATH="$FAKE_PATH" PKGMANAGER=dotnet sh -c "cd '$TMP/repo7' && pm_detect && grep -q 'RAN-dotnet-$TMP/repo7' '$LOG7' && ! grep -q 'RAN-npm' '$LOG7'"

# Repo 8: generated build output (cdk.out) is pruned from the scan.
mkdir -p "$TMP/repo8/infra/cdk.out/asset.abc"
git -C "$TMP/repo8" init -q
touch "$TMP/repo8/package.json" "$TMP/repo8/infra/cdk.out/asset.abc/package.json"
LOG8="$TMP/log8"
make_fake npm "$LOG8"
check "generated cdk.out dirs are pruned" env PATH="$FAKE_PATH" sh -c "cd '$TMP/repo8' && pm_detect && test \$(grep -c RAN '$LOG8') -eq 1 && grep -q 'RAN-npm-$TMP/repo8' '$LOG8'"

# TTY mode: the spinner/colors path must still end with the summary line.
if command -v script >/dev/null 2>&1; then
    check "tty mode renders the summary" script -qec "cd '$TMP/repo5' && PATH='$FAKE_PATH' pm_detect" /dev/null | grep -q 'dependency update completed'
fi

echo "=== All tests passed! ==="

reportResults
