param(
	[Parameter(Mandatory = $true)] [string] $AdoOrg,
	[Parameter(Mandatory = $true)] [string] $AdoProject,
	[Parameter(Mandatory = $true)] [string] $AdoRepo,
	[Parameter(Mandatory = $true)] [string] $GithubOwner,
	[Parameter(Mandatory = $true)] [string] $GithubRepo,
	[switch] $Public
)

$ErrorActionPreference = 'Stop'

# Read tokens from environment
$adoPAT = $env:ADO_PAT
$githubToken = $env:GITHUB_PAT

if (-not $adoPAT) { throw "Environment variable ADO_PAT is not set." }
if (-not $githubToken) { throw "Environment variable GITHUB_PAT is not set." }

# Build URLs
$adoUrl = "https://dev.azure.com/$AdoOrg/$AdoProject/_git/$AdoRepo"
$githubUrl = "https://github.com/$GithubOwner/$GithubRepo.git"

# Create authenticated URLs for git operations
$adoAuth = $adoUrl -replace '^https://', "https://$adoPAT@"
$ghAuth = $githubUrl -replace '^https://', "https://$githubToken@"

Write-Host "=== Starting migration ==="
Write-Host "ADO URL: $adoUrl"
Write-Host "GitHub URL: $githubUrl"

# Prepare temp directory
$temp = Join-Path $PWD ("temp-migration-" + $AdoRepo)
if (Test-Path $temp) {
	Remove-Item -Recurse -Force $temp
	Write-Host "Removed existing temp directory"
}

# Clone from ADO (mirror to include all refs)
Write-Host "=== Cloning from ADO ==="
git clone --mirror $adoAuth $temp
if ($LASTEXITCODE -ne 0) {
	Write-Error "Failed to clone from ADO"
	exit 1
}

# Ensure GitHub repository exists (create if needed)
Write-Host "=== Ensuring GitHub repository exists ==="
$ghHeaders = @{ Authorization = "Bearer $githubToken"; Accept = "application/vnd.github+json" }

$repoExists = $false
try {
	Invoke-RestMethod -Uri "https://api.github.com/repos/$GithubOwner/$GithubRepo" -Headers $ghHeaders -Method Get | Out-Null
	$repoExists = $true
}
catch {
	$repoExists = $false
}

if (-not $repoExists) {
	Write-Host "GitHub repo not found. Creating '$GithubOwner/$GithubRepo'..."
	$body = @{ name = $GithubRepo; description = "Migrated from Azure DevOps"; private = (-not $Public.IsPresent) } | ConvertTo-Json

	# Determine whether to create under user or org
	$whoAmI = Invoke-RestMethod -Uri "https://api.github.com/user" -Headers $ghHeaders -Method Get
	if ($whoAmI.login -eq $GithubOwner) {
		$createUrl = "https://api.github.com/user/repos"
	} else {
		$createUrl = "https://api.github.com/orgs/$GithubOwner/repos"
	}

	Invoke-RestMethod -Uri $createUrl -Headers $ghHeaders -Method Post -Body $body | Out-Null
	Write-Host "Created GitHub repository '$GithubOwner/$GithubRepo'."
}
else {
	Write-Host "GitHub repository '$GithubOwner/$GithubRepo' already exists."
}

# Configure GitHub remote and push
Write-Host "=== Configuring GitHub remote ==="
Set-Location $temp
git remote set-url origin $ghAuth 2>$null
if ($LASTEXITCODE -ne 0) {
	git remote add origin $ghAuth
}

Write-Host "=== Pushing to GitHub (mirror) ==="
git push --mirror
if ($LASTEXITCODE -ne 0) {
	Write-Error "Failed to push to GitHub"
	exit 1
}

Write-Host "=== Migration complete ==="
Set-Location ..