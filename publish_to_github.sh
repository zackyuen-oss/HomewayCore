#!/usr/bin/env bash
# Publishes this folder to a new GitHub repo under YOUR account.
# Usage:  ./publish_to_github.sh [repo-name] [private|public]
# Example: ./publish_to_github.sh homeway private
set -euo pipefail

REPO_NAME="${1:-homeway}"
VISIBILITY="${2:-private}"

if [[ "$VISIBILITY" != "private" && "$VISIBILITY" != "public" ]]; then
  echo "Second argument must be 'private' or 'public'." >&2
  exit 1
fi

command -v git >/dev/null || { echo "git is not installed. Run: xcode-select --install" >&2; exit 1; }
command -v gh  >/dev/null || { echo "GitHub CLI is not installed. Run: brew install gh" >&2; exit 1; }

cd "$(dirname "$0")"

if grep -q "\[Your name\]" LICENSE; then
  echo "Reminder: replace [Your name] in LICENSE before publishing publicly."
fi

# Sign in to GitHub in your browser if you are not already signed in.
gh auth status >/dev/null 2>&1 || gh auth login

[ -d .git ] || git init
git add .
git commit -m "Initial prototype: core alert engine, iPhone setup, watch app" || echo "Nothing new to commit."
git branch -M main

gh repo create "$REPO_NAME" "--$VISIBILITY" --source=. --remote=origin --push \
  --description "Free iPhone and Apple Watch app to help people with dementia get home and help family and police find them. Early prototype."

echo "Done. Your repo: $(gh repo view --json url -q .url)"
