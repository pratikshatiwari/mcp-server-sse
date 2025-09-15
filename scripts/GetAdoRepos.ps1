param(
    [string]$Org,
    [string]$Project
)

if (-not $Org) {
    $Org = Read-Host "Enter Azure DevOps Organization name"
}
if (-not $Project) {
    $Project = Read-Host "Enter Azure DevOps Project name"
}

$Pat = $env:ADO_PAT
if (-not $Pat) {
    Write-Error "ADO_PAT environment variable not set."
    exit 1
}

$headers = @{
    Authorization = "Basic " + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$Pat"))
}

$url = "https://dev.azure.com/$Org/$Project/_apis/git/repositories?api-version=7.1-preview.1"

try {
    $response = Invoke-RestMethod -Uri $url -Headers $headers -Method Get
    $repos = $response.value | Select-Object Name, Id, Url, DefaultBranch
    $repos | ConvertTo-Json -Depth 10 | Write-Output
}
catch {
    Write-Error "Error fetching repositories: $_"
    exit 1
}
