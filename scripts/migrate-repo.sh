#!/bin/bash
set -euo pipefail

# ------------------------------
# Parameters
# ------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    -AdoOrg) ADO_ORG="$2"; shift 2 ;;
    -AdoProject) ADO_PROJECT="$2"; shift 2 ;;
    -AdoRepo) ADO_REPO="$2"; shift 2 ;;
    -GithubOwner) GITHUB_OWNER="$2"; shift 2 ;;
    -GithubRepo) GITHUB_REPO="$2"; shift 2 ;;
    -Public) PUBLIC=true; shift ;;
    *) echo "Unknown parameter $1"; exit 1 ;;
  esac
done

# ------------------------------
# Check required environment variables
# ------------------------------
if [[ -z "${ADO_PAT:-}" ]]; then
  echo "❌ Environment variable ADO_PAT is not set."
  exit 1
fi

if [[ -z "${GITHUB_PAT:-}" ]]; then
  echo "❌ Environment variable GITHUB_PAT is not set."
  exit 1
fi

# ------------------------------
# Build URLs
# ------------------------------
ADO_URL="https://dev.azure.com/$ADO_ORG/$ADO_PROJECT/_git/$ADO_REPO"
GITHUB_URL="https://github.com/$GITHUB_OWNER/$GITHUB_REPO.git"

# Authenticated URLs
ADO_AUTH="${ADO_URL/https:\/\/}/$ADO_PAT@"
GITHUB_AUTH="${GITHUB_URL/https:\/\/}/$GITHUB_PAT@"

echo "=== Starting migration ==="
echo "ADO URL: $ADO_URL"
echo "GitHub URL: $GITHUB_URL"

# ------------------------------
# Prepare temp directory
# ------------------------------
TEMP_DIR="$PWD/temp-migration-$ADO_REPO"
if [[ -d "$TEMP_DIR" ]]; then
  rm -rf "$TEMP_DIR"
  echo "Removed existing temp directory"
fi

# ------------------------------
# Clone from ADO (mirror)
# ------------------------------
echo "=== Cloning from ADO ==="
git clone --mirror "https://$ADO_PAT@$ADO_URL" "$TEMP_DIR"

# ------------------------------
# Ensure GitHub repository exists
# ------------------------------
GITHUB_HEADERS="Authorization: token $GITHUB_PAT"
if ! curl -s -o /dev/null -H "$GITHUB_HEADERS" "https://api.github.com/repos/$GITHUB_OWNER/$GITHUB_REPO"; then
  echo "GitHub repo not found. Creating '$GITHUB_OWNER/$GITHUB_REPO'..."
  
  BODY=$(jq -n \
    --arg name "$GITHUB_REPO" \
    --arg desc "Migrated from Azure DevOps" \
    --argjson private "${PUBLIC:-false}" \
    '{name:$name, description:$desc, private:$private}')
  
  WHOAMI=$(curl -s -H "$GITHUB_HEADERS" https://api.github.com/user | jq -r '.login')
  
  if [[ "$WHOAMI" == "$GITHUB_OWNER" ]]; then
    CREATE_URL="https://api.github.com/user/repos"
  else
    CREATE_URL="https://api.github.com/orgs/$GITHUB_OWNER/repos"
  fi
  
  curl -s -X POST -H "$GITHUB_HEADERS" -d "$BODY" "$CREATE_URL" > /dev/null
  echo "Created GitHub repository '$GITHUB_OWNER/$GITHUB_REPO'."
else
  echo "GitHub repository '$GITHUB_OWNER/$GITHUB_REPO' already exists."
fi

# ------------------------------
# Configure GitHub remote and push
# ------------------------------
echo "=== Configuring GitHub remote ==="
cd "$TEMP_DIR"
if ! git remote set-url origin "https://$GITHUB_PAT@$GITHUB_URL" 2>/dev/null; then
  git remote add origin "https://$GITHUB_PAT@$GITHUB_URL"
fi

echo "=== Pushing to GitHub (mirror) ==="
git push --mirror
echo "=== Migration complete ==="
cd ..