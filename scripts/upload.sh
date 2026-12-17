#!/bin/bash
# Archive, sign and upload a Research Station app to App Store Connect.
#
#   upload.sh <app> [ios|mac|both] [--no-upload]
#
#   <app>        heuristiceval | usabilitylab | findingshub
#   ios|mac|both which builds to make (default: both)
#   --no-upload  sign and export an .ipa / .pkg for checking, upload nothing,
#                and leave the build number as it was
#
# What it does, in order (stops at the first failure):
#   1. Builds the app's local `main` (local is the primary copy; GitHub is the
#      remote). If the app folder is on main, it builds there and commits the
#      bump there; if the folder is on another branch, it uses a temporary
#      checkout of main. main is fast-forwarded from origin first. Refuses if
#      local main has diverged from origin, or has uncommitted changes other
#      than the ones Xcode makes by itself (Package.resolved, xcshareddata).
#   2. Raises CURRENT_PROJECT_VERSION in project.yml by 1 and runs xcodegen.
#   3. Archives in Release for each platform, signing with the team account
#      that is signed in to Xcode (Settings › Accounts) via
#      -allowProvisioningUpdates. No App Store Connect API key is used.
#   4. Checks the archived app's CFBundleVersion is the new build number.
#   5. Exports with ExportOptions-upload.plist (or -export.plist).
#   6. After an upload, commits the build bump to local `main`
#      ("<App> 0.1.0 (N): uploaded for iOS and Mac"). Nothing is pushed.
#
# Output: archives, exports and full logs go in "<App folder>/build/", next to
# the git repo (e.g. "Heuristic Eval/build/logs/"). The screen shows one line
# per step; on a failure it shows the first error line and the log to open.
set -euo pipefail

usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
SUITE="$(cd "$SCRIPTS/../.." && pwd)"

APP_ID="${1:-}"; shift || true
PLATFORMS="both"; UPLOAD=1
for arg in "$@"; do
    case "$arg" in
        ios|mac|both) PLATFORMS="$arg" ;;
        --no-upload)  UPLOAD=0 ;;
        *) usage ;;
    esac
done

case "$APP_ID" in
    heuristiceval) APP="HeuristicEval"; FOLDER="Heuristic Eval" ;;
    usabilitylab)  APP="UsabilityLab";  FOLDER="Usability Lab" ;;
    findingshub)   APP="FindingsHub";   FOLDER="Findings Hub" ;;
    *) usage ;;
esac
case "$PLATFORMS" in
    both) LIST="ios mac" ;;
    *)    LIST="$PLATFORMS" ;;
esac

REPO="$SUITE/$FOLDER/$APP"
BUILD="$SUITE/$FOLDER/build"
LOGS="$BUILD/logs"
STAMP="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$LOGS"

say()  { printf '%s\n' "$*"; }
UPLOADED=(); COMMITTED=0
fail() {
    commit_bump
    say "✗ $1"
    if [ -n "${2:-}" ] && [ -f "$2" ]; then
        local line
        line="$(grep -m1 -E 'error:|Error Domain|failed|FAILED' "$2" || true)"
        [ -n "$line" ] && say "  ${line#"${line%%[![:space:]]*}"}"
        say "  Full log: $2"
    fi
    exit 1
}

# Commit the build bump once anything has been uploaded with it (also called
# from fail(), so a Mac failure after an iOS upload still keeps the number).
commit_bump() {
    [ "$COMMITTED" -eq 0 ] && [ "${#UPLOADED[@]}" -gt 0 ] || return 0
    COMMITTED=1
    local what
    what="$(printf '%s and ' "${UPLOADED[@]}")"; what="${what% and }"
    git -C "$WT" add project.yml "$APP.xcodeproj"
    git -C "$WT" commit -q -m "$APP $VERSION ($NEW): uploaded for $what" \
        -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
    say "• Committed the build bump to local main ($(git -C "$WT" rev-parse --short HEAD)). Not pushed."
}

command -v xcodegen >/dev/null || fail "xcodegen not found (brew install xcodegen)"
[ -d "$REPO/.git" ] || fail "No git repo at $REPO"

# 1. A clean checkout of main --------------------------------------------------
git -C "$REPO" fetch -q origin main || fail "git fetch failed"
BEHIND="$(git -C "$REPO" rev-list --count main..origin/main)"
AHEAD="$(git -C "$REPO" rev-list --count origin/main..main)"
if [ "$BEHIND" -gt 0 ] && [ "$AHEAD" -gt 0 ]; then
    fail "Local main has diverged from origin/main ($AHEAD ahead, $BEHIND behind). Sort that out first."
fi

# Is main already checked out somewhere (a person's or session's folder)?
MAIN_AT="$(git -C "$REPO" worktree list --porcelain \
    | awk '/^worktree /{w=substr($0,10)} /^branch refs\/heads\/main$/{print w}')"
TEMP_WT=""
if [ -n "$MAIN_AT" ]; then
    WT="$MAIN_AT"
    # Files Xcode rewrites by itself (Package.resolved, xcshareddata) don't count.
    DIRTY="$(git -C "$WT" status --porcelain | grep -vE 'Package\.resolved$|xcshareddata/' || true)"
    [ -z "$DIRTY" ] \
        || fail "main is checked out at $WT with uncommitted changes. Commit or stash them first:
$DIRTY"
    [ "$BEHIND" -eq 0 ] || git -C "$WT" merge -q --ff-only origin/main || fail "Could not fast-forward main at $WT"
else
    [ "$BEHIND" -eq 0 ] || git -C "$REPO" fetch -q origin main:main || fail "Could not fast-forward local main"
    WT="$BUILD/main-worktree"
    git -C "$REPO" worktree prune
    [ ! -e "$WT" ] || fail "$WT already exists (an earlier run stopped early?). Run: git -C \"$REPO\" worktree remove --force \"$WT\""
    git -C "$REPO" worktree add -q "$WT" main || fail "Could not check out main in a temporary worktree"
    TEMP_WT="$WT"
fi

PRE_DIRTY="$(git -C "$WT" diff --name-only)"
cleanup() {
    # Put back anything the build changed that wasn't committed (the bump on
    # --no-upload or a failure, Package.resolved files Xcode rewrote), then
    # remove the temporary worktree.
    # Only files that were unchanged before the run are put back, so Xcode's
    # own edits in a person's folder stay as they were.
    local f
    git -C "$WT" diff --name-only 2>/dev/null | while IFS= read -r f; do
        printf '%s\n' "$PRE_DIRTY" | grep -qxF "$f" || git -C "$WT" checkout -q -- "$f" 2>/dev/null || true
    done
    if [ -n "$TEMP_WT" ]; then
        git -C "$REPO" worktree remove --force "$TEMP_WT" 2>/dev/null || true
    fi
}
trap cleanup EXIT

# build/ is where outputs go if someone runs xcodebuild inside the repo.
if ! grep -qxF 'build/' "$WT/.gitignore" 2>/dev/null; then
    printf 'build/\n' >> "$WT/.gitignore"
    git -C "$WT" commit -q -m "Ignore build/ (upload outputs)" -- .gitignore
    say "• Added build/ to .gitignore (local commit on main)"
fi

HEAD_SHORT="$(git -C "$WT" rev-parse --short HEAD)"

# 2. Build bump -------------------------------------------------------------------
YML="$WT/project.yml"
OLD="$(sed -nE 's/^[[:space:]]*CURRENT_PROJECT_VERSION:[[:space:]]*"?([0-9]+)"?.*/\1/p' "$YML" | head -1)"
VERSION="$(sed -nE 's/^[[:space:]]*MARKETING_VERSION:[[:space:]]*"?([0-9.]+)"?.*/\1/p' "$YML" | head -1)"
[ -n "$OLD" ] && [ -n "$VERSION" ] || fail "Could not read MARKETING_VERSION / CURRENT_PROJECT_VERSION from project.yml"
NEW=$((OLD + 1))
sed -i '' -E "s/^([[:space:]]*CURRENT_PROJECT_VERSION:[[:space:]]*)\"?$OLD\"?/\1\"$NEW\"/" "$YML"
(cd "$WT" && xcodegen generate --quiet) > "$LOGS/$STAMP-xcodegen.log" 2>&1 \
    || fail "xcodegen failed" "$LOGS/$STAMP-xcodegen.log"
say "• $APP $VERSION ($NEW) from main $HEAD_SHORT$([ "$UPLOAD" -eq 1 ] || echo ', no upload')"

if [ "$UPLOAD" -eq 1 ]; then OPTIONS="$SCRIPTS/ExportOptions-upload.plist"; else OPTIONS="$SCRIPTS/ExportOptions-export.plist"; fi
CACHE="$HOME/Library/Caches/ResearchStationChecks"
UPLOADED=()

for P in $LIST; do
    if [ "$P" = ios ]; then NAME="iOS"; DEST="generic/platform=iOS"; PLIST_IN="Info.plist"
    else                    NAME="Mac"; DEST="generic/platform=macOS"; PLIST_IN="Contents/Info.plist"; fi
    ARCHIVE="$BUILD/$APP-$NAME.xcarchive"
    LOG="$LOGS/$STAMP-$NAME-archive.log"

    # 3. Archive
    rm -rf "$ARCHIVE"
    if ! (cd "$WT" && xcodebuild archive \
            -project "$APP.xcodeproj" -scheme "$APP" -configuration Release \
            -destination "$DEST" -archivePath "$ARCHIVE" \
            -derivedDataPath "$BUILD/DerivedData" \
            -clonedSourcePackagesDirPath "$CACHE/packages" \
            -allowProvisioningUpdates) > "$LOG" 2>&1; then
        fail "$NAME archive failed" "$LOG"
    fi
    say "  ✓ $NAME archive"

    # 4. The build number really is the new one
    APPDIR="$(find "$ARCHIVE/Products/Applications" -maxdepth 1 -name '*.app' | head -1)"
    GOT="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APPDIR/$PLIST_IN" 2>/dev/null || echo '?')"
    GOTV="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APPDIR/$PLIST_IN" 2>/dev/null || echo '?')"
    [ "$GOT" = "$NEW" ] && [ "$GOTV" = "$VERSION" ] \
        || fail "$NAME archive has version $GOTV ($GOT), expected $VERSION ($NEW). Not uploading."

    # 5. Upload (or export for checking)
    OUT="$BUILD/$([ "$UPLOAD" -eq 1 ] && echo upload || echo export)-$NAME"
    LOG="$LOGS/$STAMP-$NAME-$([ "$UPLOAD" -eq 1 ] && echo upload || echo export).log"
    rm -rf "$OUT"
    if ! xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OPTIONS" \
            -exportPath "$OUT" -allowProvisioningUpdates > "$LOG" 2>&1; then
        say "  ✗ $NAME $([ "$UPLOAD" -eq 1 ] && echo upload || echo export) failed"
        FAILED_LOG="$LOG"; FAILED_NAME="$NAME"
        break
    fi
    if [ "$UPLOAD" -eq 1 ]; then
        say "  ✓ $NAME uploaded ($VERSION ($NEW)); App Store Connect will process it"
        UPLOADED+=("$NAME")
    else
        PRODUCT="$(find "$OUT" -maxdepth 1 \( -name '*.ipa' -o -name '*.pkg' \) | head -1)"
        say "  ✓ $NAME signed: ${PRODUCT#"$SUITE/"}"
    fi
done

# 6. Keep the build number used, even if only one platform got through, so the
#    next run doesn't try to reuse it.
commit_bump

if [ -n "${FAILED_LOG:-}" ]; then
    fail "$FAILED_NAME stopped; see the log" "$FAILED_LOG"
fi
say "✓ Done."
