param(
    [Parameter(Mandatory = $true)] [string] $AdoOrg,
    [Parameter(Mandatory = $true)] [string] $AdoProject,
    [Parameter(Mandatory = $true)] [string] $AdoRepo,
    [Parameter(Mandatory = $true)] [string] $GithubOwner,
    [Parameter(Mandatory = $true)] [string] $GithubRepo,
    [switch] $DryRun
)

$ErrorActionPreference = "Stop"

# Read tokens from environment
$adoPAT = $env:ADO_PAT
$githubToken = $env:GITHUB_PAT
if (-not $adoPAT) { throw "Environment variable ADO_PAT is not set." }
if (-not $githubToken) { throw "Environment variable GITHUB_PAT is not set." }

$adoHeaders = @{ Authorization = "Basic " + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$adoPAT")) }
$ghHeaders = @{ Authorization = "Bearer $githubToken"; Accept = "application/vnd.github+json" }
$githubApiUrl = "https://api.github.com"

Write-Host "Fetching ADO PRs..."
$adoPrsUrl = "https://dev.azure.com/$AdoOrg/$AdoProject/_apis/git/repositories/$AdoRepo/pullrequests?api-version=6.0`&status=all`&`$top=1000"
$adoPRs = (Invoke-RestMethod -Uri $adoPrsUrl -Headers $adoHeaders).value

foreach ($adoPR in $adoPRs) {
    Write-Host "Migrating PR: $($adoPR.title) (#$($adoPR.pullRequestId))"

    $headBranch = $adoPR.sourceRefName -replace 'refs/heads/', ''
    $baseBranch = $adoPR.targetRefName -replace 'refs/heads/', ''

    # Check if PR already exists in GitHub
#    $existingPRs = Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls?head=$GithubOwner:$headBranch&base=$baseBranch&state=all" -Headers $ghHeaders
        # Check if PR already exists in GitHub
    $existingPRs = Invoke-RestMethod -Uri "$githubApiUrl/repos/${GithubOwner}/${GithubRepo}/pulls?head=${GithubOwner}:${headBranch}&base=${baseBranch}&state=all" -Headers $ghHeaders

#    $existingPRs = Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls?head=$GithubOwner:$headBranch`&base=$baseBranch`&state=all" -Headers $ghHeaders
    if ($existingPRs.Count -gt 0) {
        $ghPRNumber = $existingPRs[0].number
        Write-Host "  PR already exists in GitHub (#$ghPRNumber). Skipping creation."
    }
    else {
        if ($DryRun) {
            Write-Host " [DryRun] Would create PR: $($adoPR.title)"
            continue
        }

        $prBody = @{
            title = $adoPR.title
            head  = $headBranch
            base  = $baseBranch
            body  = "Migrated from ADO PR #$($adoPR.pullRequestId)`n`n$($adoPR.description)"
        } | ConvertTo-Json -Depth 5

        $ghPR = Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls" -Headers $ghHeaders -Method Post -Body $prBody
        $ghPRNumber = $ghPR.number
        Write-Host " Created PR #$ghPRNumber in GitHub."
    }

    # Migrate reviewers
    if ($adoPR.reviewers) {
        $reviewerLogins = @()
        foreach ($rev in $adoPR.reviewers) {
            $reviewerLogins += $rev.uniqueName.Split("@")[0]
        }
        if ($reviewerLogins.Count -gt 0 -and -not $DryRun) {
            $assignBody = @{ reviewers = $reviewerLogins } | ConvertTo-Json
            Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls/$ghPRNumber/requested_reviewers" -Headers $ghHeaders -Method Post -Body $assignBody
            Write-Host "👥 Added reviewers: $($reviewerLogins -join ', ')"
        }
    }

    # Migrate comments & review threads
    $commentsUrl = "https://dev.azure.com/$AdoOrg/$AdoProject/_apis/git/repositories/$AdoRepo/pullRequests/$($adoPR.pullRequestId)/threads?api-version=6.0"
    $reviewThreadsResp = (Invoke-RestMethod -Uri $commentsUrl -Headers $adoHeaders)

    foreach ($thread in $reviewThreadsResp.value) {
        foreach ($comment in $thread.comments) {
            $author = $comment.author.displayName
            $content = $comment.content
            $created = $comment.publishedDate

            $ghCommentBody = " **$author** (originally at $created)`n`n$content"

            if (-not $DryRun) {
                $commentPayload = @{ body = $ghCommentBody } | ConvertTo-Json
                Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/issues/$ghPRNumber/comments" -Headers $ghHeaders -Method Post -Body $commentPayload
            }
        }
    }

    # Close PR if needed
    if ($adoPR.status -in @("abandoned", "completed")) {
        if (-not $DryRun) {
            $state = if ($adoPR.status -eq "abandoned") { "closed" } else { "closed" }
            $updateBody = @{ state = $state } | ConvertTo-Json
            Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls/$ghPRNumber" -Headers $ghHeaders -Method Patch -Body $updateBody
            Write-Host " Closed PR #$ghPRNumber (ADO status: $($adoPR.status))"
        }
    }
}

Write-Host " PR migration completed."
