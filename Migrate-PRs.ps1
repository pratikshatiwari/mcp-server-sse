param(
    [string]$AdoOrg,
    [string]$AdoProject,
    [string]$AdoRepo,
    [string]$GithubOwner,
    [string]$GithubRepo,
    [switch]$DryRun
)

# --- Auth tokens ---
$adoPat     = $env:ADO_PAT
$githubPat  = $env:GITHUB_PAT

if (-not $adoPat)    { throw "Missing ADO_PAT environment variable" }
if (-not $githubPat) { throw "Missing GITHUB_PAT environment variable" }

$adoAuthHeader = @{ Authorization = "Basic " + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$adoPat")) }
$githubAuthHeader = @{
    Authorization = "token $githubPat"
    Accept        = "application/vnd.github+json"
}

$adoApiUrl    = "https://dev.azure.com/$AdoOrg/$AdoProject/_apis/git/repositories/$AdoRepo"
$githubApiUrl = "https://api.github.com"

Write-Host "Fetching ADO PRs..."
$adoPRs = Invoke-RestMethod -Uri "$adoApiUrl/pullrequests?api-version=6.0&`$top=100&status=all" -Headers $adoAuthHeader

foreach ($pr in $adoPRs.value) {
    Write-Host "`nMigrating PR: $($pr.title) (#$($pr.pullRequestId))"

    $sourceBranch = $pr.sourceRefName.Replace("refs/heads/","")
    $targetBranch = $pr.targetRefName.Replace("refs/heads/","")

    # Create a unique GitHub branch name for each PR
    $ghBranchName = "ado-pr-$($pr.pullRequestId)-$sourceBranch"

    # Prepare PR payload
    $prBody = "$($pr.description)`n`n(Migrated from ADO PR #$($pr.pullRequestId) by $($pr.createdBy.displayName) on $($pr.creationDate))"

    $prPayload = @{
        title = $pr.title
        body  = $prBody
        head  = "$GithubOwner:$ghBranchName"
        base  = $targetBranch
    } | ConvertTo-Json -Depth 3

    if ($DryRun) {
        Write-Host "🟡 [DryRun] Would create GitHub PR from $ghBranchName → $targetBranch"
        continue
    }

    try {
        $ghPR = Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/pulls" `
            -Method Post -Headers $githubAuthHeader -Body $prPayload

        Write-Host "✅ Created GitHub PR #$($ghPR.number) for ADO PR #$($pr.pullRequestId)"
    }
    catch {
        Write-Host "❌ Failed to create PR for ADO PR #$($pr.pullRequestId): $($_.Exception.Message)"
        continue
    }

    # --- Fetch & migrate review comments ---
    $reviewThreadsUrl = "$adoApiUrl/pullRequests/$($pr.pullRequestId)/threads?api-version=6.0"
    $reviewThreadsResp = Invoke-RestMethod -Uri $reviewThreadsUrl -Headers $adoAuthHeader

    foreach ($thread in $reviewThreadsResp.value) {
        foreach ($comment in $thread.comments) {
            $author = $comment.author.displayName
            $publishedDate = $comment.publishedDate
            $content = $comment.content -replace "`r","" -replace "`n","`n"

            $reviewBody = "**$author** on $publishedDate`n`n$content"

            if ($DryRun) {
                Write-Host "   🟡 [DryRun] Would add review comment: $reviewBody"
                continue
            }

            try {
                $reviewPayload = @{ body = $reviewBody } | ConvertTo-Json
                Invoke-RestMethod -Uri "$githubApiUrl/repos/$GithubOwner/$GithubRepo/issues/$($ghPR.number)/comments" `
                    -Method Post -Headers $githubAuthHeader -Body $reviewPayload
                Write-Host "   💬 Migrated comment from $author"
            }
            catch {
                Write-Host "   ❌ Failed to migrate comment from $author: $($_.Exception.Message)"
            }
        }
    }
}

Write-Host "`n✔️ Migration complete."
