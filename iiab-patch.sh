#!/bin/bash
set -e

# ===================================================================================
# IIAB App Patch Maintenance Tool
# ===================================================================================
#
# This script automates the process of maintaining a patch for an IIAB App
# against upstream changes. It handles git repository management, rebasing, and
# patch export.
#
# Workflow:
#   1. ./iiab_patch.sh update <new_version>
#      - Clones/Updates the IIAB App repo in a temporary directory.
#      - Applies the current patch.
#      - Rebases the patched code onto the new upstream version.
#      - If conflicts occur, it pauses for you to fix them manually.
#
#   2. (If conflicts occurred)
#      - Go to /tmp/app-patch-work
#      - Fix conflicts, 'git add .', 'git rebase --continue'
#
#   3. ./iiab_patch.sh finish <new_version>
#      - Exports the rebased commit difference back to the patch file.
#
#   Adding new changes:
#   1. ./iiab_patch.sh setup
#   2. Go to /tmp/app-patch-work
#   3. Make changes and commit them
#   4. ./iiab_patch.sh finish
# ===================================================================================

# Configuration
GIT_REPO="https://<app_git_url>"
WORK_DIR="/tmp/app-patch-work"
# Determine the absolute path of the patch file relative to this script
SCRIPT_DIR="$(dirname "$(realpath "$0")")"
PATCH_FILE="$(realpath "$SCRIPT_DIR/../roles/app/files/0001-Fix-IIAB-Compatibility.patch")"
UPSTREAM_BRANCH="main"

echo "=== IIAB App Patch Maintenance Tool ==="
echo "Patch File: $PATCH_FILE"

usage() {
    echo ""
    echo "Usage: $0 [command] <args>"
    echo ""
    echo "Commands:"
    echo "  setup               Reset workspace and apply current patch (for manual inspection)"
    echo "  update <version>    Fetch upstream and rebase the patch onto <version>"
    echo "  finish [version]    Export the rebased patch back to the roles directory"
    echo "                      (Default version: main)"
    echo "  help                Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0 update v6.4.0      # Start update to v6.4.0"
    echo "  $0 finish v6.4.0      # Save changes after rebase is done"
    echo "  $0 finish             # Save changes relative to main (default)"
    echo ""
    exit 1
}

setup_workspace() {
    echo "Work Directory: $WORK_DIR"
    
    # 1. Setup workspace
    if [ -d "$WORK_DIR" ]; then
        if [ -d "$WORK_DIR/.git" ]; then
             echo "Updating existing repository..."
             cd "$WORK_DIR"
             git fetch origin
             git checkout . || true
             git clean -fd || true
             git checkout main
             git branch -D patch-maintenance || true
        else
             echo "Cleaning up invalid work directory..."
             rm -rf "$WORK_DIR"
             git clone "$GIT_REPO" "$WORK_DIR"
             cd "$WORK_DIR"
        fi
    else
        echo "Cloning IIAB App..."
        git clone "$GIT_REPO" "$WORK_DIR"
        cd "$WORK_DIR"
    fi

    # 2. Apply current patch
    echo "Creating patch branch..."
    git checkout -b patch-maintenance
    
    echo "Applying current patch..."
    # Try to apply cleanly first
    if git apply --check "$PATCH_FILE" 2>/dev/null; then
        git apply "$PATCH_FILE"
        git add .
        git commit -m "Apply local IIAB patches"
        echo "Patch applied successfully."
    else
        echo "WARNING: Patch does not apply cleanly to main."
        echo "Attempting 3-way merge apply..."
        if git apply --3way "$PATCH_FILE"; then
             git add .
             git commit -m "Apply local IIAB patches"
             echo "Patch applied with conflicts handled via 3-way merge."
        else
             echo "ERROR: Failed to apply patch."
             echo "Please manually fix conflicts in $WORK_DIR"
             exit 1
        fi
    fi
}

do_update() {
    VERSION="$1"
    if [ -z "$VERSION" ]; then
        echo "Error: version argument required for update"
        usage
    fi
    
    setup_workspace
    
    echo "Fetching origin..."
    git fetch origin
    
    echo "Rebasing onto $VERSION..."
    if git rebase "origin/$VERSION"; then
         echo "Rebase successful!"
         echo "Run '$0 finish $VERSION' to export the patch."
    else
         echo ""
         echo "CONFLICTS DETECTED"
         echo "------------------"
         echo "1. Go to $WORK_DIR"
         echo "2. Fix the conflicts."
         echo "3. Run 'git add <files>'"
         echo "4. Run 'git rebase --continue'"
         echo "5. Once rebase is complete, run '$0 finish $VERSION'"
         exit 1
    fi
}

do_finish() {
    VERSION="$1"
    if [ -z "$VERSION" ]; then
        echo "No version specified, defaulting to main"
        VERSION="main"
    fi
    
    if [ ! -d "$WORK_DIR" ]; then
         echo "Error: Work directory not found. Run setup or update first."
         exit 1
    fi
    
    cd "$WORK_DIR"
    echo "Exporting patch..."
    git diff "origin/$VERSION" > "$PATCH_FILE"
    echo "Done! Patch updated at $PATCH_FILE"
}

# Main Dispatch
COMMAND="$1"
ARG="$2"

case "$COMMAND" in
    update)
        do_update "$ARG"
        ;;
    finish)
        do_finish "$ARG"
        ;;
    setup|"")
        setup_workspace
        ;;
    *)
        usage
        ;;
esac
