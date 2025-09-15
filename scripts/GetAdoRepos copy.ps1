param(
    [Parameter(Mandatory = $true)]
    [string]$AdoOrg,

    [Parameter(Mandatory = $true)]
    [string]$AdoProject,

    [Parameter(Mandatory = $true)]
    [string]$AdoPat
)

$base64AuthInfo = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$AdoPat"))

$uri = "https://dev.azure.com/$AdoOrg/$AdoProject/_apis/git/repositories?api-version=7.1-preview.1"

# $uri = "https://dev.azure.com/PratikshaTiwari/DemoAppp/_apis/git/repositories?api-version=7.1-preview.1"

try {
    $response = Invoke-RestMethod -Uri $uri -Headers @{Authorization=("Basic {0}" -f $base64AuthInfo)} -Method Get

    $repos = $response.value | ForEach-Object {
        [PSCustomObject]@{
            Name        = $_.name
            Id          = $_.id
            Url         = $_.webUrl
            DefaultBranch = $_.defaultBranch
        }
    }

    $repos | ConvertTo-Json -Depth 5
}
catch {
    Write-Error "Error fetching repositories: $_"
    exit 1
}