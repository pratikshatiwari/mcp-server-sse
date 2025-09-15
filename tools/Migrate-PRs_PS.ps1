param(
    [Parameter(Mandatory = $true)] [string] $AdoOrg,
    [Parameter(Mandatory = $true)] [string] $AdoProject,
    [Parameter(Mandatory = $true)] [string] $AdoRepo,
    [Parameter(Mandatory = $true)] [string] $GithubOwner,
    [Parameter(Mandatory = $true)] [string] $GithubRepo,
    [switch] $MigrateComments = $true,
    [switch] $MigrateReviews = $true,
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
$adoRepoUrl = "$adoProjectUrl/_git/$AdoRepo"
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

Write-Host "=== Starting PR Migration ===" -ForegroundColor Green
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

# Function to get ADO PR details including comments and reviews
function Get-AdoPRDetails {
    param([string]$PRId)
    
    try {
        # Get PR details - try different API versions
        $prDetails = $null
        $apiVersions = @("7.0", "6.0", "5.1")
        
        foreach ($version in $apiVersions) {
            try {
                $prUrl = "$adoProjectUrl/_apis/git/repositories/$AdoRepo/pullrequests/$PRId?api-version=$version"
                $prDetails = Invoke-RestMethod -Uri $prUrl -Headers $adoHeaders -Method Get
                Write-Host "    Using API version $version for PR details" -ForegroundColor Gray
                break
            }
            catch {
                continue
            }
        }
        
        if (-not $prDetails) {
            Write-Warning "    Failed to get PR details with any API version"
            return $null
        }
        
        # Get PR comments - try different API versions
        $comments = @()
        foreach ($version in $apiVersions) {
            try {
                $commentsUrl = "$adoProjectUrl/_apis/git/repositories/$AdoRepo/pullrequests/$PRId/threads?api-version=$version"
                $commentsResponse = Invoke-RestMethod -Uri $commentsUrl -Headers $adoHeaders -Method Get
                $comments = $commentsResponse.value
                Write-Host "    Using API version $version for comments" -ForegroundColor Gray
                break
            }
            catch {
                continue
            }
        }
        
        # Get PR reviews - try different API versions
        $reviews = @()
        foreach ($version in $apiVersions) {
            try {
                $reviewsUrl = "$adoProjectUrl/_apis/git/repositories/$AdoRepo/pullrequests/$PRId/reviewers?api-version=$version"
                $reviewsResponse = Invoke-RestMethod -Uri $reviewsUrl -Headers $adoHeaders -Method Get
                $reviews = $reviewsResponse.value
                Write-Host "    Using API version $version for reviews" -ForegroundColor Gray
                break
            }
            catch {
                continue
            }
        }
        
        return @{
            PR = $prDetails
            Comments = $comments
            Reviews = $reviews
        }
    }
    catch {
        Write-Warning "Failed to get details for PR $PRId : $($_.Exception.Message)"
        return $null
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
        $body = @{
            title = $AdoPR.title
            body = $AdoPR.description
            head = $SourceBranch
            base = $TargetBranch
        } | ConvertTo-Json -Depth 10
        
        $url = "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls"
        $response = Invoke-RestMethod -Uri $url -Headers $ghHeaders -Method Post -Body $body
        
        Write-Host "Created GitHub PR #$($response.number): $($response.title)" -ForegroundColor Green
        return $response
    }
    catch {
        Write-Error "Failed to create GitHub PR: $($_.Exception.Message)"
        return $null
    }
}

# Function to add comments to GitHub PR
function Add-GitHubPRComments {
    param(
        [int]$PRNumber,
        [array]$Comments
    )
    
    foreach ($comment in $Comments) {
        try {
            if ($comment.comments -and $comment.comments.Count -gt 0) {
                foreach ($threadComment in $comment.comments) {
                    $body = @{
                        body = $threadComment.content
                    } | ConvertTo-Json
                    
                    $url = "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls/$PRNumber/comments"
                    Invoke-RestMethod -Uri $url -Headers $ghHeaders -Method Post -Body $body | Out-Null
                    Write-Host "  Added comment from $($threadComment.author.displayName)" -ForegroundColor Cyan
                }
            }
        }
        catch {
            Write-Warning "Failed to add comment: $($_.Exception.Message)"
        }
    }
}

# Function to add reviews to GitHub PR
function Add-GitHubPRReviews {
    param(
        [int]$PRNumber,
        [array]$Reviews
    )
    
    foreach ($review in $Reviews) {
        try {
            $state = switch ($review.vote) {
                10 { "APPROVED" }
                -10 { "CHANGES_REQUESTED" }
                default { "COMMENTED" }
            }
            
            $body = @{
                body = "Migrated review from ADO - $($review.displayName)"
                event = $state
            } | ConvertTo-Json
            
            $url = "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls/$PRNumber/reviews"
            Invoke-RestMethod -Uri $url -Headers $ghHeaders -Method Post -Body $body | Out-Null
            Write-Host "  Added review from $($review.displayName) - $state" -ForegroundColor Cyan
        }
        catch {
            Write-Warning "Failed to add review: $($_.Exception.Message)"
        }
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
    
    # Sort PRs by creation date (oldest first)
    $sortedPRs = $adoPRs | Sort-Object creationDate
    
    $migratedCount = 0
    $failedCount = 0
    
    foreach ($adoPR in $sortedPRs) {
        Write-Host "`nProcessing PR: $($adoPR.title) (ID: $($adoPR.pullRequestId))" -ForegroundColor White
        
        if ($DryRun) {
            Write-Host "  [DRY RUN] Would migrate PR: $($adoPR.title)" -ForegroundColor Gray
            continue
        }
        
        try {
            # Determine source and target branches
            $sourceBranch = $adoPR.sourceRefName -replace 'refs/heads/', ''
            $targetBranch = $adoPR.targetRefName -replace 'refs/heads/', ''
            
            Write-Host "  Source: $sourceBranch -> Target: $targetBranch" -ForegroundColor Gray
            
            # Create GitHub PR
            $githubPR = New-GitHubPullRequest -AdoPR $adoPR -SourceBranch $sourceBranch -TargetBranch $targetBranch
            
            if ($githubPR) {
                $migratedCount++
                
                # Close PR if it was closed in ADO
                if ($adoPR.status -eq "abandoned" -or $adoPR.status -eq "completed") {
                    $closeBody = @{ state = "closed" } | ConvertTo-Json
                    $closeUrl = "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls/$($githubPR.number)"
                    Invoke-RestMethod -Uri $closeUrl -Headers $ghHeaders -Method Patch -Body $closeBody | Out-Null
                    Write-Host "  Closed PR (was $($adoPR.status) in ADO)" -ForegroundColor Gray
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
        
        # Add a small delay to avoid rate limiting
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
