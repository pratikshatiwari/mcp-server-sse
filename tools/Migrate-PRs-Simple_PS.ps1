param(
    [Parameter(Mandatory = $true)] [string] $AdoOrg,
    [Parameter(Mandatory = $true)] [string] $AdoProject,
    [Parameter(Mandatory = $true)] [string] $AdoRepo,
    [Parameter(Mandatory = $true)] [string] $GithubOwner,
    [Parameter(Mandatory = $true)] [string] $GithubRepo,
    [switch] $DryRun = $false
)

$ErrorActionPreference = 'Stop'

# Read tokens from environment
$adoPAT = $env:ADO_PAT
$githubToken = $env:GITHUB_PAT

if (-not $adoPAT) { throw "Environment variable ADO_PAT is not set." }
if (-not $githubToken) { throw "Environment variable GITHUB_PAT is not set." }

# Build URLs
$adoBaseUrl = "https://dev.azure.com/$AdoOrg"
$adoProjectUrl = "$adoBaseUrl/$AdoProject"
$githubApiUrl = "https://api.github.com"

# Headers for API calls
$adoHeaders = @{ 
    Authorization = "Basic " + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$adoPAT"))
    'Content-Type' = 'application/json'
}
$ghHeaders = @{ 
    Authorization = "Bearer $githubToken"
    Accept = "application/vnd.github+json"
    'X-GitHub-Api-Version' = '2022-11-28'
}

Write-Host "=== Starting Simple PR Migration ===" -ForegroundColor Green
Write-Host "ADO Organization: $AdoOrg" -ForegroundColor Yellow
Write-Host "ADO Project: $AdoProject" -ForegroundColor Yellow
Write-Host "ADO Repository: $AdoRepo" -ForegroundColor Yellow
Write-Host "GitHub Owner: $GithubOwner" -ForegroundColor Yellow
Write-Host "GitHub Repository: $GithubRepo" -ForegroundColor Yellow
Write-Host "Dry Run: $DryRun" -ForegroundColor Yellow
Write-Host ""

# Function to get ADO Pull Requests
function Get-AdoPullRequests {
    try {
        $url = "$adoProjectUrl/_apis/git/repositories/$AdoRepo/pullrequests?api-version=6.0&status=all&`$top=1000"
        $response = Invoke-RestMethod -Uri $url -Headers $adoHeaders -Method Get
        return $response.value
    }
    catch {
        Write-Error "Failed to get ADO Pull Requests: $($_.Exception.Message)"
        return @()
    }
}

# Function to create GitHub Pull Request
function New-GitHubPullRequest {
    param(
        [object]$AdoPR,
        [string]$SourceBranch,
        [string]$TargetBranch
    )
    
    try {
        $prBody = if ($AdoPR.description) { $AdoPR.description } else { "Migrated from Azure DevOps PR #$($AdoPR.pullRequestId)" }
        
        $body = @{
            title = $AdoPR.title
            body = $prBody
            head = $SourceBranch
            base = $TargetBranch
        } | ConvertTo-Json -Depth 10
        
        $url = "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls"
        $response = Invoke-RestMethod -Uri $url -Headers $ghHeaders -Method Post -Body $body
        
        Write-Host "  ✓ Created GitHub PR #$($response.number): $($response.title)" -ForegroundColor Green
        return $response
    }
    catch {
        Write-Error "  ✗ Failed to create GitHub PR: $($_.Exception.Message)"
        return $null
    }
}

# Main migration logic
try {
    Write-Host "Fetching ADO Pull Requests..." -ForegroundColor Blue
    $adoPRs = Get-AdoPullRequests
    
    if ($adoPRs.Count -eq 0) {
        Write-Host "No Pull Requests found in ADO repository." -ForegroundColor Yellow
        return
    }
    
    Write-Host "Found $($adoPRs.Count) Pull Requests in ADO" -ForegroundColor Green
    
    $migratedCount = 0
    $failedCount = 0
    
    foreach ($adoPR in $adoPRs) {
        Write-Host "`nProcessing PR: $($adoPR.title) (ID: $($adoPR.pullRequestId))" -ForegroundColor White
        
        if ($DryRun) {
            Write-Host "  [DRY RUN] Would migrate PR: $($adoPR.title)" -ForegroundColor Gray
            continue
        }
        
        try {
            $sourceBranch = $adoPR.sourceRefName -replace 'refs/heads/', ''
            $targetBranch = $adoPR.targetRefName -replace 'refs/heads/', ''
            
            Write-Host "  Source: $sourceBranch -> Target: $targetBranch" -ForegroundColor Gray
            
            $githubPR = New-GitHubPullRequest -AdoPR $adoPR -SourceBranch $sourceBranch -TargetBranch $targetBranch
            
            if ($githubPR) {
                $migratedCount++
                
                # Close PR if it was closed in ADO
                if ($adoPR.status -eq "abandoned" -or $adoPR.status -eq "completed") {
                    try {
                        $closeBody = @{ state = "closed" } | ConvertTo-Json
                        $closeUrl = "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls/$($githubPR.number)"
                        Invoke-RestMethod -Uri $closeUrl -Headers $ghHeaders -Method Patch -Body $closeBody | Out-Null
                        Write-Host "  ✓ Closed PR (was $($adoPR.status) in ADO)" -ForegroundColor Gray
                    }
                    catch {
                        Write-Warning "  Could not close PR: $($_.Exception.Message)"
                    }
                }
            }
            else {
                $failedCount++
            }
        }
        catch {
            Write-Error "  Failed to process PR $($adoPR.pullRequestId): $($_.Exception.Message)"
            $failedCount++
        }
        
        Start-Sleep -Seconds 1
    }
    
    Write-Host "`n=== PR Migration Summary ===" -ForegroundColor Green
    Write-Host "Total PRs found: $($adoPRs.Count)" -ForegroundColor White
    Write-Host "Successfully migrated: $migratedCount" -ForegroundColor Green
    Write-Host "Failed: $failedCount" -ForegroundColor Red
    
    if ($DryRun) {
        Write-Host "`nThis was a dry run. No actual changes were made." -ForegroundColor Yellow
    }
}
catch {
    Write-Error "PR migration failed: $($_.Exception.Message)"
    exit 1
}

Write-Host "`nPR Migration completed!" -ForegroundColor Green

