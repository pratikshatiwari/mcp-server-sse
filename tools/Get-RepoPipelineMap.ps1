param(
    [Parameter(Mandatory = $true)] [string] $AdoOrg,
    [Parameter(Mandatory = $true)] [string] $AdoProject
)

$ErrorActionPreference = 'Stop'

$pat = $env:ADO_PAT
if (-not $pat) { throw "Environment variable ADO_PAT is not set." }

$headers = @{ Authorization = "Basic " + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":" + $pat)) }

function Get-ClassicMappings {
    param([string]$org, [string]$project)
    $items = @()
    try {
        $defs = (Invoke-RestMethod -Uri ("https://dev.azure.com/{0}/{1}/_apis/build/definitions?api-version=7.1-preview.7" -f $org, $project) -Headers $headers -Method Get).value
    } catch { $defs = @() }

    foreach ($def in $defs) {
        $repoName = "Unknown"
        try {
            $defDetail = Invoke-RestMethod -Uri ("https://dev.azure.com/{0}/{1}/_apis/build/definitions/{2}?api-version=7.1-preview.7" -f $org, $project, $def.id) -Headers $headers -Method Get
            if ($defDetail.repository -and $defDetail.repository.name) { $repoName = $defDetail.repository.name }
        } catch { }
        $items += [PSCustomObject]@{
            Project      = $project
            PipelineType = 'Classic'
            PipelineName = $def.name
            Repository   = $repoName
        }
    }
    return $items
}

function Get-YamlMappings {
    param([string]$org, [string]$project)
    $items = @()
    try {
        $pipes = (Invoke-RestMethod -Uri ("https://dev.azure.com/{0}/{1}/_apis/pipelines?api-version=7.1-preview.1" -f $org, $project) -Headers $headers -Method Get).value
    } catch { $pipes = @() }

    foreach ($pipe in $pipes) {
        $repoName = "Unknown"
        try {
            $pd = Invoke-RestMethod -Uri ("https://dev.azure.com/{0}/{1}/_apis/pipelines/{2}?api-version=7.1-preview.1" -f $org, $project, $pipe.id) -Headers $headers -Method Get
            if ($pd.configuration -and $pd.configuration.repository -and $pd.configuration.repository.name) { $repoName = $pd.configuration.repository.name }
        } catch { }

        if ($repoName -eq 'Unknown') {
            try {
                $runs = Invoke-RestMethod -Uri ("https://dev.azure.com/{0}/{1}/_apis/pipelines/{2}/runs?$top=1&api-version=7.1-preview.1" -f $org, $project, $pipe.id) -Headers $headers -Method Get
                if ($runs.count -gt 0) {
                    $rid = $runs.value[0].id
                    $rd = Invoke-RestMethod -Uri ("https://dev.azure.com/{0}/{1}/_apis/pipelines/{2}/runs/{3}?api-version=7.1-preview.1" -f $org, $project, $pipe.id, $rid) -Headers $headers -Method Get
                    if ($rd.resources -and $rd.resources.repositories) {
                        $firstKey = ($rd.resources.repositories.psobject.Properties | Select-Object -First 1).Name
                        if ($firstKey) { $repoName = $rd.resources.repositories.$firstKey.repository.name }
                    }
                }
            } catch { }
        }

        $items += [PSCustomObject]@{
            Project      = $project
            PipelineType = 'YAML'
            PipelineName = $pipe.name
            Repository   = $repoName
        }
    }
    return $items
}

$classic = Get-ClassicMappings -org $AdoOrg -project $AdoProject
$yaml = Get-YamlMappings -org $AdoOrg -project $AdoProject
$all = $classic + $yaml

if ($all.Count -eq 0) {
    Write-Host "No pipelines found or access denied."
    exit 0
}

$all | Sort-Object Project, Repository, PipelineName | Tee-Object -Variable out | Format-Table -AutoSize
$out | Export-Csv -Path "RepoToPipelineMap.csv" -NoTypeInformation -Encoding UTF8
Write-Host "Saved RepoToPipelineMap.csv"


