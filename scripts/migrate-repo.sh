#!/usr/bin/env bash
set -e
set -o pipefail

# --------------------------
# Parameters
# --------------------------
while [[ $# -gt 0 ]]; do
  case $1 in
    -AdoOrg) ADO_ORG="$2"; shift 2 ;;
    -AdoProject) ADO_PROJECT="$2"; shift 2 ;;
    -AdoRepo) ADO_REPO="$2"; shift 2 ;;
    -GithubOwner) GITHUB_OWNER="$2"; shift 2 ;;
    -GithubRepo) GITHUB_REPO="$2"; shift 2 ;;
    -Public) PUBLIC=true; shift ;;
    *) echo "Unknown parameter $1"; exit 1 ;;
  esac
done

# --------------------------
# Validate environment variables
# --------------------------
if [[ -z "$ADO_PAT" ]]; then
  echo "❌ Environment variable ADO_PAT is not set."
  exit 1
fi

if [[ -z "$GITHUB_PAT" ]]; then
  echo "❌ Environment variable GITHUB_PAT is not set."
  exit 1
fi

# --------------------------
# URLs
# --------------------------
ADO_URL="https://dev.azure.com/$ADO_ORG/$ADO_PROJECT/_git/$ADO_REPO"
GITHUB_URL="https://github.com/$GITHUB_OWNER/$GITHUB_REPO.git"

ADO_AUTH="${ADO_URL/https:\/\//https://$ADO_PAT@}"
GITHUB_AUTH="${GITHUB_URL/https:\/\//https://$GITHUB_PAT@}"

echo "=== Starting migration ==="
echo "ADO URL: $ADO_URL"
echo "GitHub URL: $GITHUB_URL"

# --------------------------
# Temp directory
# --------------------------
TEMP_DIR="./temp-migration-$ADO_REPO"
if [[ -d "$TEMP_DIR" ]]; then
  rm -rf "$TEMP_DIR"
  echo "Removed existing temp directory"
fi

# --------------------------
# Clone from ADO
# --------------------------
echo "=== Cloning from ADO ==="
git clone --mirror "$ADO_AUTH" "$TEMP_DIR"

# --------------------------
# Ensure GitHub repo exists
# --------------------------
REPO_EXISTS=$(curl -s -o /dev/null -w "%{http_code}" \
  -H "Authorization: Bearer $GITHUB_PAT" \
  -H "Accept: application/vnd.github+json" \
  "https://api.github.com/repos/$GITHUB_OWNER/$GITHUB_REPO")

if [[ "$REPO_EXISTS" -ne 200 ]]; then
  echo "GitHub repo not found. Creating '$GITHUB_OWNER/$GITHUB_REPO'..."
  CREATE_URL="https://api.github.com/user/repos"
  # Check if owner is org
  LOGIN=$(curl -s -H "Authorization: Bearer $GITHUB_PAT" https://api.github.com/user | jq -r '.login')
  if [[ "$LOGIN" != "$GITHUB_OWNER" ]]; then
    CREATE_URL="https://api.github.com/orgs/$GITHUB_OWNER/repos"
  fi
  PRIVATE=true
  if [[ "$PUBLIC" == true ]]; then
    PRIVATE=false
  fi
  curl -s -X POST "$CREATE_URL" \
    -H "Authorization: Bearer $GITHUB_PAT" \
    -H "Accept: application/vnd.github+json" \
    -d "{\"name\":\"$GITHUB_REPO\",\"description\":\"Migrated from Azure DevOps\",\"private\":$PRIVATE}"
  echo "Created GitHub repository '$GITHUB_OWNER/$GITHUB_REPO'."
else
  echo "GitHub repository '$GITHUB_OWNER/$GITHUB_REPO' already exists."
fi

# --------------------------
# Push to GitHub
# --------------------------
cd "$TEMP_DIR"
git remote set-url origin "$GITHUB_AUTH" 2>/dev/null || git remote add origin "$GITHUB_AUTH"
echo "=== Pushing to GitHub (mirror) ==="
git push --mirror
echo "=== Migration complete ==="
cd ..
