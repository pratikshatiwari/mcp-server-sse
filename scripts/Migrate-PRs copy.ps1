param(
    [Parameter(Mandatory = $true)] [string] $AdoOrg,
    [Parameter(Mandatory = $true)] [string] $AdoProject,
    [Parameter(Mandatory = $true)] [string] $AdoRepo,
    [Parameter(Mandatory = $true)] [string] $GithubOwner,
    [Parameter(Mandatory = $true)] [string] $GithubRepo,
    [switch] $DryRun
)

$ErrorActionPreference = 'Stop'

# Tokens from environment
$adoPAT = $env:ADO_PAT
$githubToken = $env:GITHUB_PAT
if (-not $adoPAT) { throw "Environment variable ADO_PAT is not set." }
if (-not $githubToken) { throw "Environment variable GITHUB_PAT is not set." }

$adoBaseUrl = "https://dev.azure.com/$AdoOrg"
$adoProjectUrl = "$adoBaseUrl/$AdoProject"
$githubApiUrl = "https://api.github.com"

$adoHeaders = @{
    Authorization = "Basic " + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$adoPAT"))
    "Content-Type" = "application/json"
}

$ghHeaders = @{
    Authorization = "Bearer $githubToken"
    Accept = "application/vnd.github+json"
    "X-GitHub-Api-Version" = "2022-11-28"
}

# Fetch ADO PRs
Write-Host " Fetching ADO PRs..."
$adoPRsResp = Invoke-RestMethod -Uri "$adoProjectUrl/_apis/git/repositories/$AdoRepo/pullrequests?api-version=6.0`&status=all`&`$top=1000" -Headers $adoHeaders -Method Get
$adoPRs = $adoPRsResp.value

if ($adoPRs.Count -eq 0) { Write-Host " No PRs found"; exit 0 }

foreach ($adoPR in $adoPRs | Sort-Object creationDate) {

    $sourceBranch = $adoPR.sourceRefName -replace "refs/heads/", ""
    $targetBranch = $adoPR.targetRefName -replace "refs/heads/", ""

    Write-Host " Migrating PR: $($adoPR.title) (#$($adoPR.pullRequestId))"

    if ($DryRun) { Write-Host " [DryRun] Would create PR: $($adoPR.title)"; continue }

    # Create GitHub PR
    $ghPRBody = @{
        title = $adoPR.title
        body  = $adoPR.description
        head  = $sourceBranch
        base  = $targetBranch
    } | ConvertTo-Json -Depth 10

    $ghPR = Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls" -Headers $ghHeaders -Method Post -Body $ghPRBody
    $ghPRNumber = $ghPR.number
    Write-Host " Created GitHub PR #$ghPRNumber"

    # Close PR if abandoned/completed
    if ($adoPR.status -in @("abandoned", "completed")) {
        $closeBody = @{ state = "closed" } | ConvertTo-Json
        Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls/$ghPRNumber" -Headers $ghHeaders -Method Patch -Body $closeBody
        Write-Host " Closed PR #$ghPRNumber (ADO status: $($adoPR.status))"
    }

    # Map ADO reviewers → GitHub requested reviewers
    if ($adoPR.reviewers) {
        $requestedReviewers = @()
        foreach ($r in $adoPR.reviewers) { $requestedReviewers += $r.displayName }
        if ($requestedReviewers.Count -gt 0) {
            $reviewerBody = @{ reviewers = $requestedReviewers } | ConvertTo-Json
            Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls/$ghPRNumber/requested_reviewers" -Headers $ghHeaders -Method Post -Body $reviewerBody
            Write-Host "👥 Requested reviewers added: $($requestedReviewers -join ', ')"
        }
    }

    # Migrate general comments
    $threadsUrl = "$adoProjectUrl/_apis/git/repositories/$AdoRepo/pullrequests/$($adoPR.pullRequestId)/threads?api-version=6.0"
    $threadsResp = Invoke-RestMethod -Uri $threadsUrl -Headers $adoHeaders -Method Get
    foreach ($thread in $threadsResp.value) {
        foreach ($comment in $thread.comments) {
            $author = $comment.author.displayName
            $content = $comment.content
            $ghCommentBody = " **$author**: $content"

            $bodyObj = @{ body = $ghCommentBody } | ConvertTo-Json
            Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/issues/$ghPRNumber/comments" -Headers $ghHeaders -Method Post -Body $bodyObj
            Write-Host " Migrated comment by $author"
        }
    }

    # Migrate inline review comments
    $reviewThreadsUrl = "$adoProjectUrl/_apis/git/repositories/$AdoRepo/pullrequests/$($adoPR.pullRequestId)/reviewers?api-version=6.0"
    $reviewThreadsResp = Invoke-RestMethod -Uri $reviewThreadsUrl -Headers $adoHeaders -Method Get
    foreach ($review in $reviewThreadsResp.value) {
        $author = $review.displayName
        $vote = switch ($review.vote) {
            10 {"Approved"}
            5  {"Approved with suggestions"}
            0  {"No vote"}
            -5 {"Waiting for author"}
            -10 {"Rejected"}
        }
       

        # Get the original ADO timestamp
        $originalTime = (Get-Date $review.publishedDate -Format "yyyy-MM-dd HH:mm:ss")

        # Build the GitHub comment body with timestamp preserved
        $ghReviewBody = " **$author** ($vote)`n" +
                        "`n$content" +
                        "`n---" +
                        "`n*Originally commented on $originalTime (ADO)*"


        Write-Host $ghReviewBody

        # If there are inline comments per reviewer, you can loop here and create PR review comments via:
        # POST /repos/{owner}/{repo}/pulls/{pull_number}/reviews
        # Note: requires review submission (GitHub API) per file/path
    }

    Start-Sleep -Milliseconds 500
}

Write-Host " PR migration completed."
